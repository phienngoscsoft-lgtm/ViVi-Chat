package com.example.chat.user;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.UserNicknameEntity;
import com.example.chat.chat.conversation.UserNicknameRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.room.RoomAutoNameService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;

/**
 * Tên hiển thị nằm ở {@code users.display_name}, nhưng có ba bản sao đã
 * denormalized và một lớp cache trên máy người dùng. Đổi tên xong mà không đụng
 * tới chúng thì tên cũ đóng băng lại — đó là trạng thái trước khi có lớp này.
 *
 * <p>Ba việc, theo thứ tự:
 * <ol>
 *   <li>làm mới tên người gửi trong mọi khối trích dẫn trỏ tới người này,</li>
 *   <li>ghép lại tên các nhóm chưa đặt tên mà người này là thành viên,</li>
 *   <li>phát {@code profile.updated} để máy của mọi người liên quan patch cache
 *       ngay, thay vì chờ lần đồng bộ kế tiếp.</li>
 * </ol>
 *
 * <p>Điểm tinh tế ở bước 3: mỗi người nhận được publish vào kênh riêng của họ,
 * nên tên trong payload là tên mà CHÍNH HỌ nhìn thấy — ai đã đặt biệt danh cho
 * người này thì nhận lại biệt danh, không bị tên mới đè lên.
 *
 * <p>Fan-out theo đúng khuôn {@code AvatarChannelPublisher} của feature 015.
 */
@Component
public class DisplayNameChangePropagator {

    private static final Logger log = LoggerFactory.getLogger(DisplayNameChangePropagator.class);

    private static final String EVENT_TYPE = "profile.updated";

    private final CentrifugoClient centrifugo;
    private final ConversationMemberRepository memberRepo;
    private final UserNicknameRepository nicknameRepo;
    private final MessageRepository messageRepo;
    private final RoomAutoNameService autoNameService;

    public DisplayNameChangePropagator(CentrifugoClient centrifugo,
                                       ConversationMemberRepository memberRepo,
                                       UserNicknameRepository nicknameRepo,
                                       MessageRepository messageRepo,
                                       RoomAutoNameService autoNameService) {
        this.centrifugo = centrifugo;
        this.memberRepo = memberRepo;
        this.nicknameRepo = nicknameRepo;
        this.messageRepo = messageRepo;
        this.autoNameService = autoNameService;
    }

    /** Gọi sau khi {@code users.display_name} đã đổi thật sự. */
    public void propagate(String userId, String newDisplayName) {
        messageRepo.refreshReplySenderName(userId, newDisplayName);
        refreshAutoNamedRooms(userId);
        publishToEveryoneWhoSeesUser(userId, newDisplayName);
    }

    /** Nhóm chưa đặt tên lấy tên từ thành viên → phải ghép lại và báo cho nhóm. */
    private void refreshAutoNamedRooms(String userId) {
        for (var room : autoNameService.autoNamedRoomsOf(userId)) {
            String newRoomName = autoNameService.recompute(room);
            if (newRoomName == null) continue;
            publishFireAndForget(ChannelNames.room(room.getId()), Map.of(
                    "type", "room.updated",
                    "roomId", room.getId(),
                    "name", newRoomName,
                    "at", System.currentTimeMillis()));
        }
    }

    private void publishToEveryoneWhoSeesUser(String userId, String newDisplayName) {
        var nicknameByViewer = nicknameRepo.findByIdTargetId(userId).stream()
                .collect(Collectors.toMap(
                        UserNicknameEntity::getUserId,
                        UserNicknameEntity::getNickname,
                        (first, second) -> first));

        for (var receiverId : collectReceivers(userId)) {
            String nameForReceiver = nicknameByViewer.getOrDefault(receiverId, newDisplayName);
            publishFireAndForget(ChannelNames.system(receiverId),
                    buildPayload(userId, nameForReceiver));
        }
    }

    /** Luôn gồm chính user để mọi thiết bị của họ cùng cập nhật. */
    private Set<String> collectReceivers(String userId) {
        var receivers = new LinkedHashSet<>(memberRepo.findPeerUserIds(userId));
        receivers.add(userId);
        return receivers;
    }

    private Map<String, Object> buildPayload(String userId, String displayName) {
        Map<String, Object> payload = new HashMap<>();
        payload.put("type", EVENT_TYPE);
        payload.put("id", userId);
        payload.put("displayName", displayName);
        payload.put("at", System.currentTimeMillis());
        return payload;
    }

    private void publishFireAndForget(String channel, Object payload) {
        centrifugo.publish(channel, payload).subscribe(
                ok -> {},
                err -> log.warn("Publish {} lên kênh {} thất bại: {}",
                        EVENT_TYPE, channel, err.getMessage()));
    }

}
