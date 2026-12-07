package com.example.chat.chat.conversation;

import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.common.outbox.PushNotificationHandler;
import com.example.chat.notification.PushNotificationService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.util.HashMap;
import java.util.Map;
import java.util.Set;

/**
 * Silent push (không hiển thị — title/body null) đồng bộ trạng thái "đã đọc" sang các
 * thiết bị khác của chính người đọc (RT-01):
 * <ul>
 *   <li>{@code message.read} — dời mốc đã đọc của một hội thoại, ẩn notification tương ứng.</li>
 *   <li>{@code read_all_sync} — reset badge + xóa mọi notification trên di động.</li>
 * </ul>
 *
 * <p><b>Bất biến quan trọng — {@code data.chatId}:</b> client dùng {@code chatId} vừa làm
 * khoá điều hướng (route {@code /chat/:peerId}) vừa làm id của local notification
 * ({@code chatId.hashCode}). Quy ước: DM → id của người đối diện, nhóm → conversationId.
 * Push đồng bộ đọc PHẢI dùng cùng quy ước với push tin nhắn
 * ({@code chat/message/MessagePushHandler}), nếu không thì lệnh gỡ thông báo trượt
 * sang một id khác và thông báo DM ở máy đang ngủ không bao giờ được dọn.
 */
@Component
public class ReadSyncPushHandler implements PushNotificationHandler {

    private static final Logger log = LoggerFactory.getLogger(ReadSyncPushHandler.class);

    private static final String EVENT_READ = "message.read";
    private static final String EVENT_READ_ALL = "read_all_sync";
    private static final Set<String> SUPPORTED = Set.of(EVENT_READ, EVENT_READ_ALL);

    private final PushNotificationService pushNotificationService;
    private final ConversationRepository conversationRepo;

    public ReadSyncPushHandler(PushNotificationService pushNotificationService,
                               ConversationRepository conversationRepo) {
        this.pushNotificationService = pushNotificationService;
        this.conversationRepo = conversationRepo;
    }

    @Override
    public boolean supports(String eventType) {
        return SUPPORTED.contains(eventType);
    }

    @Override
    public void handle(String channel, Map<String, Object> payload) {
        String eventType = (String) payload.get("type");
        if (EVENT_READ.equals(eventType)) {
            sendReadSync(payload);
        } else if (EVENT_READ_ALL.equals(eventType)) {
            sendReadAllSync(payload);
        }
    }

    private void sendReadSync(Map<String, Object> payload) {
        String viewerId = (String) payload.get("userId");
        String conversationId = (String) payload.get("conversationId");
        String lastReadMessageId = (String) payload.get("lastReadMessageId");
        if (viewerId == null || conversationId == null) {
            return;
        }
        Map<String, String> data = new HashMap<>();
        data.put("type", "read");
        data.put("chatId", resolveChatId(conversationId, viewerId));
        data.put(PushNotificationService.CONVERSATION_ID_DATA_KEY, conversationId);
        if (lastReadMessageId != null) {
            data.put("lastReadMessageId", lastReadMessageId);
        }
        pushNotificationService.sendReadSyncPush(viewerId, data);
    }

    private void sendReadAllSync(Map<String, Object> payload) {
        String viewerId = (String) payload.get("userId");
        if (viewerId == null) {
            return;
        }
        pushNotificationService.sendReadSyncPush(viewerId, Map.of("type", "read_all"));
    }

    /**
     * Khoá thông báo/điều hướng của hội thoại nhìn từ phía {@code viewerId}: nhóm dùng
     * chính conversationId, DM dùng id người đối diện (tách ra từ {@code dm_key}).
     * Không tra được hội thoại → lùi về conversationId để vẫn gửi push (nhóm vẫn đúng,
     * DM chỉ mất tác dụng gỡ thông báo — nhẹ hơn là bỏ hẳn push).
     */
    private String resolveChatId(String conversationId, String viewerId) {
        var conversationOpt = conversationRepo.findById(conversationId);
        if (conversationOpt.isEmpty()) {
            log.warn("Không tìm thấy hội thoại {} khi gửi push đồng bộ đọc — dùng conversationId làm chatId",
                    conversationId);
            return conversationId;
        }
        var conversation = conversationOpt.get();
        if (conversation.isRoom()) {
            return conversationId;
        }
        String peerId = ChannelNames.peerFromDmKey(conversation.getDmKey(), viewerId);
        if (peerId == null) {
            log.warn("Không tách được peer từ dm_key của hội thoại {} — dùng conversationId làm chatId",
                    conversationId);
            return conversationId;
        }
        return peerId;
    }
}
