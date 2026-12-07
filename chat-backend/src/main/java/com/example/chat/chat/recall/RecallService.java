package com.example.chat.chat.recall;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageMetadata;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.pin.MessagePinEventEntity;
import com.example.chat.chat.pin.MessagePinEventRepository;
import com.example.chat.chat.pin.MessagePinRepository;
import com.example.chat.chat.reaction.MessageReactionRepository;
import com.example.chat.chat.room.RoomAccessGuard;
import com.example.chat.common.ApiException;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.config.AppProperties;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import com.example.chat.common.UlidCreator;

/**
 * Thu hồi tin nhắn trong DM và nhóm (Zalo-aligned, FR-008..FR-015).
 *
 * Hành vi:
 *  1. Validate caller là sender (FR-009 → 403 RECALL_FORBIDDEN khi không phải).
 *     Trong nhóm còn phải là thành viên của nhóm chưa giải tán.
 *  2. Idempotent: nếu tin đã recall trước đó → trả response cũ, KHÔNG publish lại (FR-012).
 *  3. Wipe text + attachmentUrl, set recalledAt (FR-010).
 *  4. Cascade xoá toàn bộ reactions (FR-013 — Zalo Round 2 Q2).
 *  5. Auto-unpin tin nếu đang ghim + log event "auto-by-recall" (FR-013a).
 *  6. Publish message.recalled event + (nếu có pin) pin.unpinned event qua kênh
 *     hội thoại — {@code chat:dm:<dmKey>} hoặc {@code chat:room:<roomId>} (FR-011).
 *  7. Bookmark KHÔNG cascade (FR-013b — sẽ xử lý ở US5).
 *  8. Giới hạn thời gian thu hồi trong vòng 24h (Zalo-aligned).
 */
@Service
public class RecallService {

    /**
     * Loại tin không cho thu hồi: tin hệ thống và lịch sử cuộc gọi do server tự
     * sinh (sender_id chỉ là người gây ra biến cố, không phải người "gửi"), bình
     * chọn và nhắc hẹn vì còn dữ liệu con của người khác (phiếu bầu, lời nhắc) mà
     * recall không dọn được.
     */
    private static final Set<String> NON_RECALLABLE_CONTENT_TYPES = Set.of(
            MessageContentType.SYSTEM,
            MessageContentType.CALL,
            MessageContentType.POLL,
            MessageContentType.APPOINTMENT);

    private final MessageRepository messageRepo;
    private final MessageReactionRepository reactionRepo;
    private final MessagePinRepository pinRepo;
    private final MessagePinEventRepository pinEventRepo;
    private final ConversationRepository conversationRepo;
    private final RoomAccessGuard roomAccessGuard;
    private final OutboxService outboxService;
    private final AppProperties props;

    public RecallService(MessageRepository messageRepo,
                         MessageReactionRepository reactionRepo,
                         MessagePinRepository pinRepo,
                         MessagePinEventRepository pinEventRepo,
                         ConversationRepository conversationRepo,
                         RoomAccessGuard roomAccessGuard,
                         OutboxService outboxService,
                         AppProperties props) {
        this.messageRepo = messageRepo;
        this.reactionRepo = reactionRepo;
        this.pinRepo = pinRepo;
        this.pinEventRepo = pinEventRepo;
        this.conversationRepo = conversationRepo;
        this.roomAccessGuard = roomAccessGuard;
        this.outboxService = outboxService;
        this.props = props;
    }

    @Transactional
    public MessageRecallDtos.RecallResponse recall(String callerId, String messageId) {
        MessageEntity msg = messageRepo.jdbcFindById(messageId)
                .orElseThrow(() -> ApiException.notFound("Message not found"));
        return recallOne(callerId, msg);
    }

    /**
     * Thu hồi nhiều tin cùng lúc (multi-select). Atomic validate trước khi ghi:
     * nếu bất kỳ tin nào không tồn tại → 404, không phải của caller → 403, cả
     * batch fail và không tin nào bị recall. Mỗi tin recall vẫn idempotent
     * (đã recall trước đó → giữ nguyên, không publish lại). Giữ thứ tự input.
     */
    @Transactional
    public MessageRecallDtos.RecallBatchResponse recallBatch(String callerId, List<String> messageIds) {
        if (messageIds == null || messageIds.isEmpty()) {
            throw ApiException.badRequest("VALIDATION_FAILED", "messageIds is required");
        }
        int max = props.messageActions().recall().maxPerBatch();
        // LinkedHashSet: dedupe nhưng giữ thứ tự xuất hiện để response ổn định.
        Set<String> distinctIds = new LinkedHashSet<>(messageIds);
        if (distinctIds.size() > max) {
            throw ApiException.badRequest("BATCH_TOO_LARGE",
                    "Batch exceeds limit of " + max + " messages");
        }

        var loaded = messageRepo.jdbcFindAllById(List.copyOf(distinctIds));
        if (loaded.size() != distinctIds.size()) {
            throw ApiException.notFound("One or more messages not found");
        }
        // Validate atomic TRƯỚC khi ghi — sai 1 tin → cả batch fail, chưa ghi gì.
        for (var m : loaded) {
            ensureRecallable(callerId, m);
        }

        Map<String, MessageEntity> byId = new LinkedHashMap<>();
        for (var m : loaded) byId.put(m.getId(), m);

        List<MessageRecallDtos.RecallResponse> results = new ArrayList<>();
        for (String id : distinctIds) {
            results.add(recallOne(callerId, byId.get(id)));
        }
        return new MessageRecallDtos.RecallBatchResponse(results);
    }

    /**
     * Thu hồi một tin đã load sẵn. Validate quyền + idempotent, sau đó wipe nội
     * dung, cascade reactions, auto-unpin và publish event. Dùng chung cho recall
     * đơn và batch.
     */
    private MessageRecallDtos.RecallResponse recallOne(String callerId, MessageEntity msg) {
        ConversationEntity conv = ensureRecallable(callerId, msg);

        // Idempotent: nếu đã recall → return existing state, không publish lại (FR-012).
        if (msg.getRecalledAt() != null) {
            return new MessageRecallDtos.RecallResponse(
                    msg.getId(), msg.getRecalledAt().toEpochMilli());
        }

        String messageId = msg.getId();
        String channel = resolveChannel(conv);

        Instant now = Instant.now();

        // 3. Wipe nội dung + set recalledAt (FR-010). Wipe cả metadata và link, không
        // chỉ text: API vốn đã giấu, nhưng nội dung không được nằm lại trong DB/backup.
        // Cùng lý do, xoá cả các bản sao trích đoạn: trong tin trả lời và trong lịch sử
        // ghim (kể cả khi tin đã được bỏ ghim từ trước).
        MessageMetadata keptMetadata = msg.getMetadata() == null
                ? null : msg.getMetadata().withOnlyStorageReference();
        if (!messageRepo.jdbcMarkRecalled(messageId, msg.getCreatedAt(), now, keptMetadata)) {
            // Một lượt thu hồi khác cùng lúc vừa thắng — nó đã dọn và phát sự kiện.
            return alreadyRecalled(messageId);
        }
        messageRepo.forgetSnippetsQuotingRecalled(messageId);
        pinEventRepo.forgetPreviewsOf(messageId);

        // 4. Cascade reactions (FR-013)
        reactionRepo.deleteAllByMessageId(messageId);

        // 5. Auto-unpin nếu đang ghim (FR-013a)
        var existingPin = pinRepo.findById(messageId).orElse(null);
        if (existingPin != null) {
            pinRepo.deleteById(messageId);
            String pinEventId = "pe_" + UlidCreator.nextUlid();
            // Không chụp trích đoạn: nội dung vừa bị thu hồi (xem bước 3).
            pinEventRepo.save(new MessagePinEventEntity(
                    pinEventId, conv.getId(), messageId, callerId,
                    "unpin", "", now));
            // Pin event riêng để client cập nhật banner ghim realtime.
            // RT-01 — qua outbox (bắn sau AFTER_COMMIT, cùng transaction với recall).
            outboxService.saveEvent(channel,
                    MessageRecallDtos.PinUnpinnedByRecallEvent.of(messageId, now.toEpochMilli()));
        }

        // 6. message.recalled event (FR-011) — RT-01: qua outbox, không publish
        // trực tiếp trong transaction (tránh "tin ma" nếu recall rollback).
        outboxService.saveEvent(channel,
                MessageRecallDtos.RecalledEvent.of(messageId, now.toEpochMilli()));

        return new MessageRecallDtos.RecallResponse(messageId, now.toEpochMilli());
    }

    private MessageRecallDtos.RecallResponse alreadyRecalled(String messageId) {
        MessageEntity current = messageRepo.jdbcFindById(messageId)
                .orElseThrow(() -> ApiException.notFound("Message not found"));
        return new MessageRecallDtos.RecallResponse(messageId, current.getRecalledAt().toEpochMilli());
    }

    /**
     * Kiểm tra caller có được thu hồi tin này không, trả về hội thoại chứa tin để
     * caller dùng tiếp (JPA first-level cache nên gọi lại trong cùng transaction
     * không phát sinh query mới).
     *
     * Trong nhóm, người đã rời nhóm hoặc nhóm đã giải tán thì không thu hồi được —
     * cùng quy tắc authz với ghim/thả cảm xúc qua {@link RoomAccessGuard}.
     */
    private ConversationEntity ensureRecallable(String callerId, MessageEntity msg) {
        if (!msg.getSenderId().equals(callerId)) {
            throw ApiException.forbidden("RECALL_FORBIDDEN",
                    "Only the sender can recall this message");
        }
        if (NON_RECALLABLE_CONTENT_TYPES.contains(msg.getContentType())) {
            throw ApiException.conflict("RECALL_NOT_ALLOWED",
                    "This message type cannot be recalled");
        }
        int windowHours = props.messageActions().recall().recallWindowHours();
        if (windowHours > 0 && msg.getCreatedAt() != null) {
            Instant deadline = msg.getCreatedAt().plus(Duration.ofHours(windowHours));
            if (Instant.now().isAfter(deadline)) {
                throw ApiException.conflict("RECALL_WINDOW_EXPIRED",
                        "Cannot recall message older than " + windowHours + " hours");
            }
        }
        ConversationEntity conv = conversationRepo.findById(msg.getConversationId())
                .orElseThrow(() -> ApiException.notFound("Conversation not found"));
        if (conv.isRoom()) {
            roomAccessGuard.loadActiveRoom(conv.getId());
            roomAccessGuard.verifyMembership(callerId, conv.getId());
        }
        return conv;
    }

    private static String resolveChannel(ConversationEntity conv) {
        if ("dm".equals(conv.getType()) && conv.getDmKey() != null) {
            return "chat:dm:" + conv.getDmKey();
        }
        // Thu hồi trong nhóm phát lên kênh nhóm để mọi thành viên đang mở nhóm
        // cùng thấy placeholder, không chỉ 2 người như DM.
        if (conv.isRoom()) {
            return ChannelNames.room(conv.getId());
        }
        throw ApiException.badRequest("UNSUPPORTED",
                "Recall is only supported in DM and room conversations");
    }
}
