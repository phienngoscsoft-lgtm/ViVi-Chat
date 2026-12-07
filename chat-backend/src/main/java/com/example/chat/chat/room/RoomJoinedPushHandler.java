package com.example.chat.chat.room;

import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.common.outbox.PushNotificationHandler;
import com.example.chat.notification.PushNotificationService;
import com.example.chat.user.UserRepository;
import org.springframework.stereotype.Component;

import java.util.Map;

/**
 * Đẩy push "bạn được thêm vào nhóm" (loại {@code room.joined}) cho từng thành viên mới.
 * Người tạo nhóm không nhận push này.
 */
@Component
public class RoomJoinedPushHandler implements PushNotificationHandler {

    private static final String EVENT_TYPE = "room.joined";
    private static final String SYSTEM_CHANNEL_PREFIX = "system:";
    private static final String FALLBACK_CREATOR_NAME = "Ai đó";
    private static final String FALLBACK_ROOM_NAME = "Nhóm mới";

    private final PushNotificationService pushNotificationService;
    private final ConversationRepository conversationRepo;
    private final UserRepository userRepo;

    public RoomJoinedPushHandler(PushNotificationService pushNotificationService,
                                 ConversationRepository conversationRepo,
                                 UserRepository userRepo) {
        this.pushNotificationService = pushNotificationService;
        this.conversationRepo = conversationRepo;
        this.userRepo = userRepo;
    }

    @Override
    public boolean supports(String eventType) {
        return EVENT_TYPE.equals(eventType);
    }

    @Override
    public void handle(String channel, Map<String, Object> payload) {
        if (!channel.startsWith(SYSTEM_CHANNEL_PREFIX)) {
            return;
        }
        String recipientId = channel.substring(SYSTEM_CHANNEL_PREFIX.length());
        String roomId = (String) payload.get("roomId");

        var roomOpt = conversationRepo.findById(roomId);
        if (roomOpt.isEmpty()) {
            return;
        }
        var room = roomOpt.get();
        if (recipientId.equals(room.getOwnerId())) {
            return; // người tạo nhóm không nhận push "được thêm vào nhóm"
        }

        String creatorName = userRepo.findById(room.getOwnerId())
                .map(com.example.chat.user.User::displayName)
                .orElse(FALLBACK_CREATOR_NAME);
        String roomName = room.getName() != null && !room.getName().isBlank()
                ? room.getName() : FALLBACK_ROOM_NAME;

        Map<String, String> data = Map.of(
                "chatId", roomId,
                "isRoom", "true",
                "type", "message");
        String roomTitle = PushNotificationService.GROUP_TITLE_BADGE + roomName;
        pushNotificationService.sendPushNotification(
                recipientId, roomTitle, creatorName + " đã thêm bạn vào nhóm", data);
    }
}
