package com.example.chat.chat.forward;

import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageService;
import com.example.chat.chat.room.RoomAccessGuard;
import com.example.chat.chat.room.RoomPermission;
import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import com.example.chat.common.ApiException;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.config.AppProperties;
import com.example.chat.user.UserRepository;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.example.chat.common.UlidCreator;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

/**
 * Chuyển tiếp tin (US4, Zalo-aligned multi-recipient).
 *
 * Atomic theo {@link Transactional}: nếu bất kỳ recipient/message vi phạm
 * (self, recalled, ngoài DM, recipient không tồn tại), toàn batch rollback —
 * 0 tin được tạo (FR-027a).
 *
 * Idempotent qua `(callerUserId, clientBatchId)`: retry → trả `response_json`
 * đã lưu lần đầu, không tạo tin trùng (FR-027).
 *
 * Auto-create DM với recipient mới (FR-028).
 */
@Service
public class ForwardService {

    private final MessageRepository messageRepo;
    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final UserRepository userRepo;
    private final MessageForwardBatchRepository batchRepo;
    private final OutboxService outboxService;
    private final ObjectMapper objectMapper;
    private final MessageService messageService;
    private final AppProperties props;
    private final DmProvisioningService dmProvisioning;
    private final RoomAccessGuard roomAccessGuard;
    private final RoomHistoryVisibility historyVisibility;

    public ForwardService(MessageRepository messageRepo,
                          ConversationRepository conversationRepo,
                          ConversationMemberRepository memberRepo,
                          UserRepository userRepo,
                          MessageForwardBatchRepository batchRepo,
                          OutboxService outboxService,
                          ObjectMapper objectMapper,
                          MessageService messageService,
                          AppProperties props,
                          DmProvisioningService dmProvisioning,
                          RoomAccessGuard roomAccessGuard,
                          RoomHistoryVisibility historyVisibility) {
        this.messageRepo = messageRepo;
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.userRepo = userRepo;
        this.batchRepo = batchRepo;
        this.outboxService = outboxService;
        this.objectMapper = objectMapper;
        this.messageService = messageService;
        this.props = props;
        this.dmProvisioning = dmProvisioning;
        this.roomAccessGuard = roomAccessGuard;
        this.historyVisibility = historyVisibility;
    }

    @Transactional(rollbackFor = Exception.class)
    public ForwardDtos.ForwardResponse forward(String callerId, ForwardDtos.ForwardRequest req) {
        int maxMessages = props.messageActions().forward().maxMessagesPerBatch();
        int maxRecipients = props.messageActions().forward().maxRecipientsPerBatch();

        // 1. Validate batch limits → 400 BATCH_TOO_LARGE
        if (req.messageIds().size() > maxMessages) {
            throw ApiException.badRequest("BATCH_TOO_LARGE",
                    "Batch exceeds limit of " + maxMessages + " messages");
        }
        if (req.recipientUserIds().size() + req.recipientRoomIds().size() > maxRecipients) {
            throw ApiException.badRequest("BATCH_TOO_LARGE",
                    "Batch exceeds limit of " + maxRecipients + " recipients");
        }

        // 2. Idempotency: nếu (caller, clientBatchId) đã có → deserialize trả lại.
        var cached = findCachedResponse(callerId, req.clientBatchId());
        if (cached != null) {
            return cached;
        }

        // 3. Validate recipients: distinct, không trùng caller, tồn tại.
        var distinctRecipients = new java.util.LinkedHashSet<>(req.recipientUserIds());
        for (var r : distinctRecipients) {
            if (r.equals(callerId)) {
                throw ApiException.badRequest("SELF_FORWARD_NOT_ALLOWED",
                        "Cannot forward to yourself");
            }
            if (userRepo.findById(r).isEmpty()) {
                throw ApiException.badRequest("RECIPIENT_NOT_FOUND",
                        "Recipient " + r + " does not exist");
            }
        }

        // 3b. Validate nhóm nhận: distinct, tồn tại + là room active, caller là member.
        var distinctRoomIds = new java.util.LinkedHashSet<>(req.recipientRoomIds());
        for (var roomId : distinctRoomIds) {
            var room = conversationRepo.findById(roomId).orElse(null);
            if (room == null || !room.isRoom() || room.isSoftDeleted()) {
                throw ApiException.badRequest("RECIPIENT_ROOM_NOT_FOUND",
                        "Room " + roomId + " does not exist");
            }
            if (memberRepo.findById(
                    new ConversationMemberEntity.Key(roomId, callerId)).isEmpty()) {
                throw ApiException.forbidden("NOT_A_MEMBER",
                        "Bạn không phải thành viên của nhóm " + roomId);
            }
            // Feature 029 FR-013 — nhóm khoá gửi tin thì chặn cả chuyển tiếp. Dùng
            // đúng cổng của luồng gửi thường để hai đường không lệch luật nhau.
            roomAccessGuard.verifyPermission(callerId, roomId, RoomPermission.SEND_MESSAGE);
        }

        if (distinctRecipients.isEmpty() && distinctRoomIds.isEmpty()) {
            throw ApiException.badRequest("NO_RECIPIENTS",
                    "At least one recipient (user or room) is required");
        }

        // 4. Load messages, validate thuộc DM của caller + chưa recall.
        var distinctMessageIds = new java.util.LinkedHashSet<>(req.messageIds());
        var orderedMessages = loadCopyableMessages(callerId, distinctMessageIds);
        boolean includeCaption = req.includeCaption();

        // 5. Sinh batchId server-side. Tạo (find-or-create) DM với mỗi recipient.
        String batchId = "fb_" + UlidCreator.nextUlid();
        Instant now = Instant.now();
        var entries = new ArrayList<ForwardDtos.ForwardedMessageEntry>(
                (distinctRecipients.size() + distinctRoomIds.size()) * distinctMessageIds.size());

        // Forward tới từng DM: tìm-hoặc-tạo DM, publish kênh chat:dm:{dmKey}.
        for (var recipientId : distinctRecipients) {
            var conv = dmProvisioning.getOrCreate(callerId, recipientId);
            String channel = "chat:dm:" + conv.getDmKey();
            for (var src : orderedMessages) {
                entries.add(forwardMessageTo(
                        callerId, conv.getId(), channel, recipientId,
                        null, src, batchId, recipientId, includeCaption));
            }
        }

        // Forward tới từng nhóm: conversationId chính là roomId, publish kênh
        // chat:room:{roomId}. Tin nhóm cần senderName để client render preview
        // "<người gửi>: <nội dung>" ngay khi tin đến (giống RoomService.sendMessage).
        String senderName = distinctRoomIds.isEmpty() ? null
                : userRepo.findById(callerId).map(u -> u.displayName()).orElse(null);
        for (var roomId : distinctRoomIds) {
            String channel = ChannelNames.room(roomId);
            for (var src : orderedMessages) {
                entries.add(forwardMessageTo(
                        callerId, roomId, channel, roomId,
                        senderName, src, batchId, null, includeCaption));
            }
        }

        var response = new ForwardDtos.ForwardResponse(batchId, entries);

        // 6. Lưu batch để retry idempotent. UNIQUE INDEX (caller, clientBatchId)
        // đảm bảo DB-level safety nếu 2 request gần đồng thời.
        rememberBatch(batchId, callerId, req.clientBatchId(), now,
                distinctMessageIds.size(), distinctRecipients.size(), response);

        return response;
    }

    /**
     * Feature 030 — Sao chép tin nhắn vào MỘT hội thoại đích đã biết id.
     *
     * <p>Dùng cho kho cá nhân "My Documents": đích không phải một người nhận hay
     * một nhóm nên không đi qua {@link #forward}, nhưng năm quy tắc nghiệp vụ
     * phía dưới thì giống hệt và không được nhân bản — chặn tin đã thu hồi, chặn
     * nhắc hẹn, chỉ chép tin thuộc hội thoại caller có mặt, giữ đầy đủ nội dung
     * và tham chiếu attachment, idempotency theo {@code clientBatchId}.
     *
     * <p>Luật riêng của từng luồng (ví dụ kho cá nhân còn chặn tin hệ thống,
     * nhật ký cuộc gọi, bình chọn) thuộc về caller — kiểm trước khi gọi vào đây.
     */
    @Transactional(rollbackFor = Exception.class)
    public ForwardDtos.ForwardResponse copyIntoConversation(
            String callerId, List<String> messageIds,
            String targetConversationId, String channel, String clientBatchId) {
        int maxMessages = props.messageActions().forward().maxMessagesPerBatch();
        if (messageIds.size() > maxMessages) {
            throw ApiException.badRequest("BATCH_TOO_LARGE",
                    "Batch exceeds limit of " + maxMessages + " messages");
        }

        var cached = findCachedResponse(callerId, clientBatchId);
        if (cached != null) {
            return cached;
        }

        var distinctMessageIds = new java.util.LinkedHashSet<>(messageIds);
        var orderedMessages = loadCopyableMessages(callerId, distinctMessageIds);

        String batchId = "fb_" + UlidCreator.nextUlid();
        Instant now = Instant.now();
        var entries = new ArrayList<ForwardDtos.ForwardedMessageEntry>(orderedMessages.size());
        for (var src : orderedMessages) {
            entries.add(forwardMessageTo(
                    callerId, targetConversationId, channel, targetConversationId,
                    null, src, batchId, null, true));
        }

        var response = new ForwardDtos.ForwardResponse(batchId, entries);
        rememberBatch(batchId, callerId, clientBatchId, now,
                distinctMessageIds.size(), 1, response);
        return response;
    }

    /**
     * Trả kết quả đã lưu của {@code (caller, clientBatchId)}, hoặc null nếu batch
     * này chưa từng chạy. Đây là chốt chống tạo bản sao thừa khi client retry.
     */
    private ForwardDtos.ForwardResponse findCachedResponse(String callerId, String clientBatchId) {
        var existing = batchRepo.findByCallerUserIdAndClientBatchId(callerId, clientBatchId)
                .orElse(null);
        if (existing == null) {
            return null;
        }
        try {
            return objectMapper.readValue(
                    existing.getResponseJson(), ForwardDtos.ForwardResponse.class);
        } catch (JsonProcessingException e) {
            throw new IllegalStateException(
                    "Failed to deserialize cached forward response", e);
        }
    }

    private void rememberBatch(String batchId, String callerId, String clientBatchId,
                               Instant now, int messageCount, int recipientCount,
                               ForwardDtos.ForwardResponse response) {
        try {
            String responseJson = objectMapper.writeValueAsString(response);
            batchRepo.save(new MessageForwardBatchEntity(
                    batchId, callerId, clientBatchId, now,
                    messageCount, recipientCount, responseJson));
        } catch (JsonProcessingException e) {
            throw new IllegalStateException(
                    "Failed to serialize forward response for idempotency", e);
        }
    }

    /**
     * Nạp các tin được phép sao chép, sắp xếp theo thời gian tạo tăng dần để bản
     * sao giữ đúng thứ tự gốc.
     *
     * <p>Ném TRƯỚC khi tạo bất kỳ tin nào, để một tin vi phạm thì cả batch không
     * để lại gì (FR-027a của feature 009).
     */
    private List<MessageEntity> loadCopyableMessages(
            String callerId, Set<String> distinctMessageIds) {
        var loaded = messageRepo.jdbcFindAllById(new ArrayList<>(distinctMessageIds));
        if (loaded.size() != distinctMessageIds.size()) {
            throw ApiException.notFound("One or more messages not found");
        }

        Set<String> sourceConvIds = new HashSet<>();
        for (var m : loaded) {
            if (m.isRecalled()) {
                throw ApiException.conflict("MESSAGE_RECALLED",
                        "Cannot forward recalled message " + m.getId());
            }
            // Nhắc hẹn gắn chặt với hội thoại tạo ra nó (người được giao, lịch
            // nhắc, quyền sửa/huỷ) nên không chuyển tiếp được — muốn hội thoại
            // khác biết thì tạo nhắc hẹn mới ở đó.
            if (MessageContentType.APPOINTMENT.equals(m.getContentType())) {
                throw ApiException.badRequest("FORWARD_NOT_SUPPORTED",
                        "Không thể chuyển tiếp nhắc hẹn " + m.getId());
            }
            sourceConvIds.add(m.getConversationId());
        }
        // Verify caller là member của tất cả conversation chứa source messages.
        Map<String, Instant> visibleFromByConversation = new HashMap<>();
        for (var convId : sourceConvIds) {
            var caller = memberRepo.findById(new ConversationMemberEntity.Key(convId, callerId))
                    .orElseThrow(() -> ApiException.notFound("One or more messages not found"));
            visibleFromByConversation.put(convId,
                    historyVisibility.visibleFromIncludingClearedHistory(caller));
        }
        // Tin nằm trước mốc tham gia (Feature 029 FR-018) hoặc trong phần lịch sử
        // người gọi đã xoá phía mình coi như không tồn tại với họ: trả cùng lỗi với
        // tin không có thật để không xác nhận id đoán mò.
        for (var m : loaded) {
            Instant visibleFrom = visibleFromByConversation.get(m.getConversationId());
            if (visibleFrom != null && !m.getCreatedAt().isAfter(visibleFrom)) {
                throw ApiException.notFound("One or more messages not found");
            }
        }

        var ordered = new ArrayList<>(loaded);
        ordered.sort(Comparator.comparing(MessageEntity::getCreatedAt));
        return ordered;
    }

    /**
     * Tạo + lưu + publish một tin forward vào một conversation đích (DM hoặc room).
     * Dùng chung cho cả hai luồng để tránh nhân bản logic copy content/link/publish.
     *
     * @param to          giá trị field {@code to} của payload realtime — recipientId
     *                    với DM, roomId với room (khớp convention DmService/RoomService).
     * @param senderName  tên hiển thị người gửi; chỉ set cho tin nhóm (client render
     *                    preview "&lt;sender&gt;: &lt;text&gt;"), null với DM.
     * @param recipientUserIdForEntry recipientUserId ghi vào response entry — null
     *                    với room (không có single recipient).
     * @param includeCaption {@code false} → tin có tệp đính kèm chỉ gửi tệp, bỏ
     *                    lời nhắn đi kèm; tin không có tệp không bị ảnh hưởng.
     */
    private ForwardDtos.ForwardedMessageEntry forwardMessageTo(
            String callerId, String targetConversationId, String channel,
            String to, String senderName, MessageEntity src, String batchId,
            String recipientUserIdForEntry, boolean includeCaption) {
        String newId = "m_" + UlidCreator.nextUlid();
        // BE-04 — Forward lưu tin mới với ĐẦY ĐỦ content_type + field tham chiếu
        // của tin gốc (attachment/sticker/contact/link), thay vì hạ mọi loại
        // ngoài sticker/contact về "text" + rớt attachment. Nhờ vậy tin forward
        // hiển thị GIỐNG HỆT lúc nhận realtime và lúc tải lại history (trước đây
        // forward ảnh/file bị lưu "text" rỗng → reload mất nội dung).
        var newMsg = new MessageEntity(
                newId, targetConversationId, callerId, null,
                src.getContentType(), null, Instant.now());
        newMsg.setForwardedFromMessageId(src.getId());
        newMsg.setForwardBatchId(batchId);
        // Feature 008/009 — attachment (ảnh/video/audio/file): copy đủ field để
        // render + xuất hiện trong mục Media/Files khi reload.
        boolean hasAttachment =
                src.getAttachmentObjectKey() != null || src.getAttachmentUrl() != null;
        if (hasAttachment) {
            // Feature 016 — forward dùng CHUNG attachment row/object với tin gốc
            // (không copy file); GC chỉ xoá object khi tin sống cuối cùng bị purge.
            newMsg.setAttachmentId(src.getAttachmentId());
            newMsg.setAttachmentObjectKey(src.getAttachmentObjectKey());
            newMsg.setAttachmentUrl(src.getAttachmentUrl());
            newMsg.setAttachmentMime(src.getAttachmentMime());
            newMsg.setAttachmentSize(src.getAttachmentSize());
            newMsg.setAttachmentName(src.getAttachmentName());
            newMsg.setAttachmentWidth(src.getAttachmentWidth());
            newMsg.setAttachmentHeight(src.getAttachmentHeight());
            newMsg.setAttachmentDurationMs(src.getAttachmentDurationMs());
        }
        // Feature 011/012 — sticker/contact: preserve ref columns để render widget.
        if (MessageContentType.STICKER.equals(src.getContentType())) {
            newMsg.setStickerId(src.getStickerId());
        }
        if (MessageContentType.CONTACT.equals(src.getContentType())) {
            newMsg.setContactUserId(src.getContactUserId());
            newMsg.setContactUsername(src.getContactUsername());
            newMsg.setContactDisplayName(src.getContactDisplayName());
            newMsg.setContactAvatarUrl(src.getContactAvatarUrl());
        }
        // Feature 026 — bình chọn chia sẻ TRỎ VỀ bản gốc thay vì nhân bản:
        // phiếu vẫn dồn về một chỗ, và quyền bỏ phiếu / đóng vẫn xét theo hội
        // thoại gốc (PollService.verifyMembership) nên người ngoài chỉ xem được.
        if (MessageContentType.POLL.equals(src.getContentType())) {
            newMsg.setPollId(src.getPollId());
        }
        if (includeCaption || !hasAttachment) {
            copyTextContent(src, newMsg);
        }
        messageRepo.jdbcSave(newMsg);

        // BE-04 — Payload realtime build từ chính entity vừa lưu qua
        // MessageService.buildPayload → nguồn sự thật DUY NHẤT, realtime khớp
        // history reload. isForwarded=true tự suy từ forwardedFromMessageId đã set.
        var payload = messageService.buildPayload(
                newMsg, callerId, to, List.of(), null, false);
        if (senderName != null) {
            payload = payload.withSenderName(senderName);
        }
        // RT-01 — Ghi event vào outbox thay vì publish trực tiếp trong transaction.
        // Bảo đảm at-least-once + chỉ bắn sau AFTER_COMMIT (không "tin ma" khi rollback),
        // đồng nhất với đường gửi DM/Room. Push notification cho recipient được
        // OutboxService xử lý (payload.type == "message").
        outboxService.saveEvent(channel, payload);

        return new ForwardDtos.ForwardedMessageEntry(
                newId, recipientUserIdForEntry, targetConversationId, src.getId());
    }

    /**
     * Chép chữ của tin gốc cùng mọi thứ suy ra từ chữ đó. Đi chung một chỗ để khi
     * bỏ lời nhắn thì không sót lại định dạng hay thẻ link của phần chữ đã bỏ.
     */
    private static void copyTextContent(MessageEntity src, MessageEntity target) {
        target.setText(src.getText());
        // Feature 040 — chuyển tiếp giữ nguyên định dạng chữ (FR-030).
        target.setTextFormat(src.getTextFormat());
        // Feature 013 + 017 — copy link metadata để tin forward cũng
        // hiển thị trong Link section + rich card; không tự fetch lại.
        target.setHasUrl(src.isHasUrl());
        target.setFirstUrl(src.getFirstUrl());
        target.setLinkTitle(src.getLinkTitle());
        target.setLinkDescription(src.getLinkDescription());
        target.setLinkImageUrl(src.getLinkImageUrl());
        target.setLinkSiteName(src.getLinkSiteName());
    }
}
