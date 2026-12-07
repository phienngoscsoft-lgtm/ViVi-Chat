package com.example.chat.chat.message;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.avatar.AvatarProperties;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.common.outbox.PushNotificationHandler;
import com.example.chat.notification.PushNotificationService;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.springframework.stereotype.Component;

import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * Đẩy push cho tin nhắn cá nhân (loại {@code message}) — cả DM lẫn nhóm, có xử lý @mention.
 *
 * <p>Tin hệ thống ({@code SYSTEM}) và thẻ nhắc hẹn ({@code APPOINTMENT}) không đẩy push
 * kiểu này; nhắc hẹn có đường push riêng ({@code appointment.reminder}).
 */
@Component
public class MessagePushHandler implements PushNotificationHandler {

    private static final String EVENT_TYPE = "message";
    private static final String DM_CHANNEL_PREFIX = "chat:dm:";
    private static final String ROOM_CHANNEL_PREFIX = "chat:room:";
    /** Feature 030 — Kênh kho cá nhân; xem lý do bỏ qua ở {@link #handle}. */
    private static final String SELF_CHANNEL_PREFIX = "chat:self:";
    private static final String FALLBACK_SENDER_NAME = "Ai đó";
    private static final String FALLBACK_ROOM_NAME = "Nhóm chat";

    private final PushNotificationService pushNotificationService;
    private final UserRepository userRepo;
    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final AvatarProperties avatarProperties;
    private final MentionUtils mentionUtils;

    public MessagePushHandler(PushNotificationService pushNotificationService,
                              UserRepository userRepo,
                              ConversationRepository conversationRepo,
                              ConversationMemberRepository memberRepo,
                              AvatarProperties avatarProperties,
                              MentionUtils mentionUtils) {
        this.pushNotificationService = pushNotificationService;
        this.userRepo = userRepo;
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.avatarProperties = avatarProperties;
        this.mentionUtils = mentionUtils;
    }

    @Override
    public boolean supports(String eventType) {
        return EVENT_TYPE.equals(eventType);
    }

    @Override
    public void handle(String channel, Map<String, Object> payload) {
        // Feature 030 (FR-007) — Kho cá nhân: người gửi và người nhận là một, nên
        // push chỉ là tiếng ồn. Nhánh dispatch bên dưới vốn đã không khớp tiền tố
        // này, nhưng chặn tường minh ở đây để bất biến "kho không sinh push" không
        // phụ thuộc vào việc ai đó sau này thêm nhánh else.
        if (channel.startsWith(SELF_CHANNEL_PREFIX)) {
            return;
        }

        String contentType = (String) payload.get("contentType");

        // Tin hệ thống (pill "Nhóm đã tạo", "⏰ Nhắc hẹn"...) và thẻ nhắc hẹn (appointment
        // card) không phải tin nhắn cá nhân → không đẩy push kiểu "message".
        if (MessageContentType.SYSTEM.equals(contentType)
                || MessageContentType.APPOINTMENT.equals(contentType)) {
            return;
        }

        String fromUserId = (String) payload.get("from");
        String messageId = (String) payload.get("id");
        Optional<User> sender = userRepo.findById(fromUserId);
        String senderName = sender.map(User::displayName).orElse(FALLBACK_SENDER_NAME);
        // Avatar trên thông báo LUÔN là avatar người gửi cụ thể (kể cả trong nhóm,
        // không phải avatar nhóm — FR-003/FR-004 của feature 032). Bản 64px
        // (smallUrl) đã đủ làm thumbnail, không cần resize riêng cho notification.
        String avatarUrl = sender.map(this::smallAvatarUrlOf).orElse(null);
        // `previewText` là bản đã dịch `<@userId>` thành tên; `text` giữ tham
        // chiếu thô cho khung chat nên không dùng được cho thông báo. Payload cũ
        // (đang nằm trong outbox lúc nâng cấp) chưa có trường này → lùi về `text`.
        String previewText = (String) payload.getOrDefault("previewText", payload.get("text"));
        // Feature 040 — tin có định dạng giữ nguyên dấu `*`… người gửi cố ý gõ.
        boolean hasFormat = payload.get("format") != null;
        String body = MessagePreviewText.forNotification(
                previewText, contentType, attachmentNameOf(payload), hasFormat);

        if (channel.startsWith(DM_CHANNEL_PREFIX)) {
            pushToDmRecipient(channel, payload, fromUserId, messageId, senderName, avatarUrl, body);
        } else if (channel.startsWith(ROOM_CHANNEL_PREFIX)) {
            pushToRoomMembers(channel, payload, fromUserId, messageId, senderName, avatarUrl, body);
        }
    }

    private void pushToDmRecipient(String channel, Map<String, Object> payload, String fromUserId,
                                   String messageId, String senderName, String avatarUrl, String body) {
        String toUserId = (String) payload.get("to");
        if (toUserId == null) {
            return;
        }
        String conversationId = dmConversationIdOf(channel);
        if (isMuted(conversationId, toUserId)) {
            return;
        }
        Map<String, String> data = pushData(fromUserId, false, messageId, avatarUrl);
        if (conversationId != null) {
            data.put(PushNotificationService.CONVERSATION_ID_DATA_KEY, conversationId);
        }
        
        String resolvedBody = mentionUtils.resolveMentions(body);
        
        pushNotificationService.sendPushNotification(toUserId, senderName, resolvedBody, data);
    }

    private void pushToRoomMembers(String channel, Map<String, Object> payload, String fromUserId,
                                   String messageId, String senderName, String avatarUrl, String body) {
        String roomId = channel.substring(ROOM_CHANNEL_PREFIX.length());
        var roomOpt = conversationRepo.findById(roomId);
        if (roomOpt.isEmpty()) {
            return;
        }
        var room = roomOpt.get();
        String roomName = room.getName() != null && !room.getName().isBlank()
                ? room.getName() : FALLBACK_ROOM_NAME;

        boolean mentionsAll = Boolean.TRUE.equals(payload.get("mentionsAll"));
        Object rawMentions = payload.get("mentionedUserIds");
        List<?> mentionedIds = rawMentions instanceof List<?> l ? l : List.of();

        String resolvedBody = mentionUtils.resolveMentions(body);

        for (var member : memberRepo.findByConversationId(roomId)) {
            String memberId = member.getUserId();
            if (memberId.equals(fromUserId)) {
                continue; // bỏ qua người gửi
            }
            boolean mentioned = mentionsAll || mentionedIds.contains(memberId);
            // Tắt tiếng hội thoại thì không đẩy push — trừ khi bị nhắc tên, khớp
            // đúng luật mà client áp cho thông báo realtime (global_chat_listener.dart).
            if (member.isMutedNow() && !mentioned) {
                continue;
            }
            Map<String, String> data = pushData(roomId, true, messageId, avatarUrl);
            data.put(PushNotificationService.CONVERSATION_ID_DATA_KEY, roomId);
            String notificationBody = mentioned
                    ? senderName + " đã nhắc đến bạn: " + resolvedBody
                    : senderName + ": " + resolvedBody;
            String roomTitle = PushNotificationService.GROUP_TITLE_BADGE + roomName;
            pushNotificationService.sendPushNotification(memberId, roomTitle, notificationBody, data);
        }
    }

    /**
     * Data payload chung cho push loại {@code message} (DM lẫn room). {@code avatarUrl}
     * chỉ được thêm khi khác {@code null} — {@code Map.of} không nhận value null nên
     * dùng map mutable thay vì literal như trước.
     *
     * <p>{@code chatId} là khoá điều hướng (DM: id người gửi), KHÔNG phải id hội thoại.
     * Nơi gọi đính thêm id hội thoại thật để push mang được số chưa đọc của riêng nó.
     */
    private static Map<String, String> pushData(String chatId, boolean isRoom, String messageId, String avatarUrl) {
        Map<String, String> data = new HashMap<>();
        data.put("chatId", chatId);
        data.put("isRoom", String.valueOf(isRoom));
        data.put("messageId", messageId);
        data.put("type", "message");
        if (avatarUrl != null) {
            data.put("avatarUrl", avatarUrl);
        }
        return data;
    }

    /** URL bản 64px avatar của {@code user}, {@code null} nếu user chưa có avatar. */
    private String smallAvatarUrlOf(User user) {
        AvatarDto avatar = AvatarDto.ofNullable(
                "user", user.avatarBaseKey(), user.avatarMime(), avatarProperties.publicBaseUrl());
        return avatar != null ? avatar.smallUrl() : null;
    }

    /**
     * Conversation id của DM ứng với kênh {@code chat:dm:<dmKey>}. Trả {@code null} khi
     * chưa có bản ghi hội thoại (tin đầu tiên của một DM vừa được tạo ở luồng khác) —
     * lúc đó chắc chắn chưa ai kịp tắt tiếng nên coi như không mute.
     */
    private String dmConversationIdOf(String channel) {
        String dmKey = channel.substring(DM_CHANNEL_PREFIX.length());
        return conversationRepo.findByDmKey(dmKey)
                .map(com.example.chat.chat.conversation.ConversationEntity::getId)
                .orElse(null);
    }

    private boolean isMuted(String conversationId, String userId) {
        if (conversationId == null) {
            return false;
        }
        return memberRepo.findById(new ConversationMemberEntity.Key(conversationId, userId))
                .map(ConversationMemberEntity::isMutedNow)
                .orElse(false);
    }

    /** Lấy tên file gốc từ nhánh {@code attachment} của payload; {@code null} nếu không có. */
    private static String attachmentNameOf(Map<String, Object> payload) {
        if (payload.get("attachment") instanceof Map<?, ?> attachment
                && attachment.get("name") instanceof String name && !name.isBlank()) {
            return name;
        }
        return null;
    }
}
