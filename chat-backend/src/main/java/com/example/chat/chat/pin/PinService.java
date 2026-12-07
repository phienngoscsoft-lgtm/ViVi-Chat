package com.example.chat.chat.pin;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageService;
import com.example.chat.chat.reaction.ReactionDtos;
import com.example.chat.chat.reaction.ReactionService;
import com.example.chat.chat.room.RoomAccessGuard;
import com.example.chat.chat.room.RoomPermission;
import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import com.example.chat.common.ApiException;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import com.example.chat.common.UlidCreator;

/**
 * Pin tin nhắn — shared cho cả conversation (Zalo-style): bất kỳ member nào ghim
 * thì cả 2 phía đều thấy. Một message chỉ có 1 row pin tại 1 thời điểm.
 *
 * Feature 025 mở rộng sang hội thoại nhóm: mọi thành viên (không phân biệt vai
 * trò) đều ghim/bỏ ghim được, và pin là trạng thái chung của cả nhóm.
 *
 * Luồng setPin:
 *  1. Resolve message → conversation;
 *  2. Verify caller là member;
 *  3. Upsert/delete `message_pins`;
 *  4. Publish event lên channel realtime;
 *  5. Trả state hiện tại của pin.
 */
@Service
public class PinService {

    /** Số ký tự tối đa lưu vào snapshot preview của 1 pin event. */
    private static final int PREVIEW_MAX_LEN = 60;

    /**
     * Feature 025 (FR-008a) — Trần số tin ghim trả về khi mở một nhóm.
     *
     * Không giới hạn số tin ĐƯỢC ghim; chỉ giới hạn số tin TRẢ VỀ, vì mỗi mục
     * kèm full message payload (có cả link tải ký tươi cho đính kèm) nên nhóm
     * ghim nhiều sẽ kéo dài thời gian mở nhóm. Tin ghim vượt trần vẫn nằm trong
     * DB và quay lại danh sách khi các ghim mới hơn bị gỡ.
     */
    private static final int MAX_ROOM_PINS_RETURNED = 50;

    private final MessageRepository messageRepo;
    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final MessagePinRepository pinRepo;
    private final MessagePinEventRepository pinEventRepo;
    private final UserRepository userRepo;
    private final ReactionService reactionService;
    private final OutboxService outboxService;
    private final MessageService messageService;
    private final com.example.chat.chat.message.MentionUtils mentionUtils;
    private final RoomAccessGuard roomAccessGuard;
    private final RoomHistoryVisibility historyVisibility;

    public PinService(MessageRepository messageRepo,
                      ConversationRepository conversationRepo,
                      ConversationMemberRepository memberRepo,
                      MessagePinRepository pinRepo,
                      MessagePinEventRepository pinEventRepo,
                      UserRepository userRepo,
                      ReactionService reactionService,
                      OutboxService outboxService,
                      MessageService messageService,
                      com.example.chat.chat.message.MentionUtils mentionUtils,
                      RoomAccessGuard roomAccessGuard,
                      RoomHistoryVisibility historyVisibility) {
        this.messageRepo = messageRepo;
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.pinRepo = pinRepo;
        this.pinEventRepo = pinEventRepo;
        this.userRepo = userRepo;
        this.reactionService = reactionService;
        this.outboxService = outboxService;
        this.messageService = messageService;
        this.mentionUtils = mentionUtils;
        this.roomAccessGuard = roomAccessGuard;
        this.historyVisibility = historyVisibility;
    }

    @Transactional
    public PinDtos.PinStateResponse setPin(String userId, String messageId, boolean pinned) {
        // FOR SHARE: sự kiện ghim chụp trích đoạn nội dung tin. Thu hồi cùng lúc phải chờ
        // lượt ghim này commit rồi mới gỡ ghim và xoá trích đoạn (rà soát DB 2026-09-26).
        MessageEntity message = messageRepo.jdbcFindByIdForShare(messageId)
                .orElseThrow(() -> ApiException.notFound("Message not found"));
        ConversationEntity conv = conversationRepo.findById(message.getConversationId())
                .orElseThrow(() -> ApiException.notFound("Conversation not found"));
        ensureMember(conv.getId(), userId);
        // Feature 029 — bỏ ghim cũng là hành động ghim: thành viên thường không
        // được tự gỡ nội dung trưởng nhóm đã ghim khi cờ tắt.
        roomAccessGuard.verifyPermission(userId, conv.getId(), RoomPermission.PIN_CONTENT);
        if (pinned && message.isRecalled()) {
            throw ApiException.conflict("MESSAGE_RECALLED", "Không thể ghim tin nhắn đã thu hồi");
        }

        String channel = resolveChannel(conv);
        var existing = pinRepo.findById(messageId).orElse(null);
        String preview = previewOf(message);

        if (pinned) {
            if (existing == null) {
                Instant now = Instant.now();
                pinRepo.save(new MessagePinEntity(messageId, conv.getId(), userId, now));
                String eventId = logEvent(conv.getId(), messageId, userId, "pin", preview, now);
                publish(channel, PinDtos.PinEvent.set(
                        messageId, userId, now.toEpochMilli(), eventId, preview));
                return new PinDtos.PinStateResponse(messageId, true, userId, now.toEpochMilli());
            }
            // Đã ghim sẵn — idempotent: không insert lại, không log event lại.
            return new PinDtos.PinStateResponse(
                    messageId, true, existing.getPinnedBy(),
                    existing.getPinnedAt().toEpochMilli());
        }

        // pinned == false
        if (existing != null) {
            pinRepo.deleteById(messageId);
            Instant now = Instant.now();
            String eventId = logEvent(conv.getId(), messageId, userId, "unpin", preview, now);
            publish(channel, PinDtos.PinEvent.unset(
                    messageId, userId, now.toEpochMilli(), eventId, preview));
        }
        return new PinDtos.PinStateResponse(messageId, false, null, null);
    }

    /**
     * Bulk-load pin events trong một cửa sổ thời gian — dùng cho history endpoint.
     * `beforeExclusive = null` ⇒ không giới hạn phía mới (trang đầu).
     */
    public List<PinDtos.PinEventDto> eventsInWindow(String conversationId,
                                                    Instant fromInclusive,
                                                    Instant beforeExclusive) {
        var rows = beforeExclusive == null
                ? pinEventRepo.findFrom(conversationId, fromInclusive)
                : pinEventRepo.findInRange(conversationId, fromInclusive, beforeExclusive);
        return rows.stream().map(PinDtos.PinEventDto::from).toList();
    }

    private String logEvent(String conversationId, String messageId, String actorId,
                             String action, String preview, Instant at) {
        String id = "pe_" + UlidCreator.nextUlid();
        pinEventRepo.save(new MessagePinEventEntity(
                id, conversationId, messageId, actorId, action, preview, at));
        return id;
    }

    /**
     * Lượt nhắc trong tin được lưu dạng {@code <@userId>}; dịch trước khi cắt để
     * banner ghim hiện tên người chứ không phải chuỗi id thô.
     */
    private String previewOf(MessageEntity m) {
        String text = mentionUtils.resolveMentions(m.getText());
        if (text == null) return "";
        String trimmed = text.trim();
        if (trimmed.length() <= PREVIEW_MAX_LEN) return trimmed;
        return trimmed.substring(0, PREVIEW_MAX_LEN) + "…";
    }

    public PinDtos.PinsResponse listPinsForDm(String userId, String peerId) {
        if (userId.equals(peerId)) {
            throw ApiException.badRequest("INVALID_PEER", "Cannot DM yourself");
        }
        userRepo.findById(peerId).orElseThrow(() -> ApiException.notFound("Peer not found"));

        String dmKey = ChannelNames.dmKey(userId, peerId);
        var conv = conversationRepo.findByDmKey(dmKey).orElse(null);
        if (conv == null) return new PinDtos.PinsResponse(List.of());
        ensureMember(conv.getId(), userId);

        var pinnedMessages = loadPinnedMessages(conv.getId(), Integer.MAX_VALUE);
        var items = new ArrayList<PinDtos.PinnedItem>(pinnedMessages.rows().size());
        for (var pin : pinnedMessages.rows()) {
            MessageEntity msg = pinnedMessages.messagesById().get(pin.getMessageId());
            if (msg == null) continue; // tin đã bị xoá cứng — bỏ qua
            // Trong DM, "to" của mỗi tin là phía đối diện người gửi.
            String recipientId = counterpartyOf(msg.getSenderId(), userId, peerId);
            var payload = messageService.buildPayload(
                    msg, userId, recipientId,
                    pinnedMessages.reactionsOf(msg),
                    null, false);
            items.add(new PinDtos.PinnedItem(pin.getPinnedBy(), pin.getPinnedAt().toEpochMilli(), payload));
        }
        return new PinDtos.PinsResponse(items);
    }

    /**
     * Feature 025 (FR-007) — Danh sách tin đang ghim của một nhóm + dấu vết ghim
     * trong cửa sổ {@code [from, before)}.
     *
     * Cố ý KHÔNG lọc theo `history_cleared_at` hay trạng thái ẩn riêng của người
     * gọi (FR-010a): ghim là trạng thái chung của nhóm, mọi thành viên phải thấy
     * cùng một danh sách. Người đã ẩn tin phía mình vẫn thấy mục ghim, chỉ là
     * không nhảy tới được — client xử lý bằng thông báo nhẹ (FR-010b).
     *
     * <p>Feature 029 FR-020 là ngoại lệ DUY NHẤT của đoạn trên: khi nhóm tắt cờ
     * đọc lịch sử, băng ghim cũng phải cắt theo mốc tham gia. Không cắt thì đây
     * thành lối rò — thành viên mới đọc trọn nội dung tin cũ ngay trên băng ghim.
     * Cờ mặc định bật nên hành vi 025 giữ nguyên tới khi trưởng nhóm siết lại.
     */
    public PinDtos.RoomPinsResponse listPinsForRoom(String callerId, String roomId,
                                                    Instant from, Instant before) {
        roomAccessGuard.loadActiveRoom(roomId);
        roomAccessGuard.verifyMembership(callerId, roomId);

        Instant visibleFrom = historyVisibility.visibleFrom(callerId, roomId);
        var pinnedMessages = loadPinnedMessages(roomId, MAX_ROOM_PINS_RETURNED);
        var items = new ArrayList<PinDtos.PinnedItem>(pinnedMessages.rows().size());
        for (var pin : pinnedMessages.rows()) {
            MessageEntity msg = pinnedMessages.messagesById().get(pin.getMessageId());
            if (msg == null) continue; // tin đã bị xoá cứng — bỏ qua (FR-010)
            if (visibleFrom != null && !msg.getCreatedAt().isAfter(visibleFrom)) continue;
            var payload = messageService
                    .buildPayload(msg, callerId, roomId, pinnedMessages.reactionsOf(msg), null, false)
                    // Nhóm nhiều người gửi → banner phải nêu đúng tên người gửi,
                    // client không suy ra được từ id hội thoại như ở DM.
                    .withSenderName(displayNameOf(msg.getSenderId()));
            items.add(new PinDtos.PinnedItem(pin.getPinnedBy(), pin.getPinnedAt().toEpochMilli(), payload));
        }
        // `from` bỏ trống ⇒ lấy toàn bộ dấu vết từ đầu; repository không nhận null.
        Instant windowStart = from != null ? from : Instant.EPOCH;
        return new PinDtos.RoomPinsResponse(items, eventsInWindow(roomId, windowStart, before));
    }

    /**
     * Gom phần đọc dữ liệu dùng chung giữa DM và nhóm: pin rows (mới nhất trước,
     * cắt theo {@code limit}), message tương ứng và snapshot reactions.
     */
    private PinnedMessages loadPinnedMessages(String conversationId, int limit) {
        var rows = pinRepo.findByConversationIdOrderByPinnedAtDesc(conversationId)
                .stream().limit(limit).toList();
        if (rows.isEmpty()) return new PinnedMessages(List.of(), Map.of(), Map.of());

        var messageIds = rows.stream().map(MessagePinEntity::getMessageId).toList();
        var byId = new java.util.HashMap<String, MessageEntity>();
        for (var m : messageRepo.jdbcFindAllById(messageIds)) byId.put(m.getId(), m);

        return new PinnedMessages(rows, byId, reactionService.snapshot(messageIds));
    }

    /** Dữ liệu thô của một danh sách ghim, trước khi dựng payload. */
    private record PinnedMessages(
            List<MessagePinEntity> rows,
            Map<String, MessageEntity> messagesById,
            Map<String, List<ReactionDtos.ReactionView>> reactionsByMessageId) {

        /** Tin đã thu hồi không lộ reactions (Feature 003). */
        List<ReactionDtos.ReactionView> reactionsOf(MessageEntity msg) {
            if (msg.isRecalled()) return List.of();
            return reactionsByMessageId.getOrDefault(msg.getId(), List.of());
        }
    }

    private String displayNameOf(String userId) {
        return userRepo.findById(userId).map(u -> u.displayName()).orElse(null);
    }

    private void publish(String channel, PinDtos.PinEvent event) {
        // RT-01 — Đưa pin event qua outbox (bắn sau AFTER_COMMIT). Không phát push.
        outboxService.saveEvent(channel, event);
    }

    private void ensureMember(String conversationId, String userId) {
        var key = new ConversationMemberEntity.Key(conversationId, userId);
        if (memberRepo.findById(key).isEmpty()) {
            throw ApiException.notFound("Message not found");
        }
    }

    private String resolveChannel(ConversationEntity conv) {
        if ("dm".equals(conv.getType()) && conv.getDmKey() != null) {
            return "chat:dm:" + conv.getDmKey();
        }
        // Feature 025 (FR-001, FR-011) — Ghim trong nhóm phát lên đúng kênh nhóm
        // để mọi thành viên đang mở nhóm nhận được, không chỉ 2 người như DM.
        if (conv.isRoom()) {
            return ChannelNames.room(conv.getId());
        }
        throw ApiException.badRequest("UNSUPPORTED", "Pins are only supported in DM and room conversations");
    }

    private static String counterpartyOf(String senderId, String viewerId, String peerId) {
        return senderId.equals(viewerId) ? peerId : viewerId;
    }
}
