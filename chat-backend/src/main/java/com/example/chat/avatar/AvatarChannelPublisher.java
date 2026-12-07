package com.example.chat.avatar;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.dm.ChannelNames;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.Map;

/**
 * Feature 015 — Phát sự kiện realtime khi avatar user/room thay đổi (FR-014).
 *
 * <p><b>Avatar user:</b> publish vào kênh {@code system:<receiverId>} của TỪNG
 * người nhận:
 * <ul>
 *   <li>chính user (multi-device),</li>
 *   <li>opponents trong các DM còn active,</li>
 *   <li>members của các nhóm user đang tham gia.</li>
 * </ul>
 * Tập đích = {@link ConversationMemberRepository#findPeerUserIds(String)} —
 * đã deduplicate và bao gồm chính user.
 *
 * <p><b>Avatar room:</b> publish vào kênh {@link ChannelNames#room(String)} —
 * tất cả thành viên đang subscribe room đều nhận.
 *
 * <p>Payload (snake_case theo convention realtime hiện hành — xem
 * {@code RoomService.publishFireAndForget}):
 * <pre>{@code
 * { "type": "avatar.updated",
 *   "subject": "user" | "room",
 *   "id": "<userId hoặc roomId>",
 *   "avatar": { smallUrl, mediumUrl, largeUrl, xlargeUrl } | null,
 *   "at": <epoch_millis> }
 * }</pre>
 *
 * <p>Fire-and-forget — không throw nếu Centrifugo down (log warn).
 */
@Component
public class AvatarChannelPublisher {

    private static final Logger log = LoggerFactory.getLogger(AvatarChannelPublisher.class);

    private final CentrifugoClient centrifugo;
    private final ConversationMemberRepository memberRepo;

    public AvatarChannelPublisher(CentrifugoClient centrifugo,
                                  ConversationMemberRepository memberRepo) {
        this.centrifugo = centrifugo;
        this.memberRepo = memberRepo;
    }

    /** Phát event avatar_updated cho user. {@code avatar} = null nghĩa là user đã xoá avatar. */
    public void publishUserAvatar(String userId, AvatarDto avatar) {
        var receivers = collectReceivers(userId);
        var payload = buildPayload("user", userId, avatar);
        for (var receiverId : receivers) {
            publishFireAndForget(ChannelNames.system(receiverId), payload);
        }
    }

    /** Phát event avatar_updated cho room. */
    public void publishRoomAvatar(String roomId, AvatarDto avatar) {
        var payload = buildPayload("room", roomId, avatar);
        publishFireAndForget(ChannelNames.room(roomId), payload);
    }

    /** Tập userId nhận event avatar user — luôn bao gồm chính user (đảm bảo multi-device). */
    private java.util.Set<String> collectReceivers(String userId) {
        var set = new LinkedHashSet<>(memberRepo.findPeerUserIds(userId));
        set.add(userId); // defensive — user mới (chưa có conversation nào) vẫn nhận event của chính mình.
        return set;
    }

    /** Payload event. {@code avatar} có thể null khi user/admin xoá. */
    private Map<String, Object> buildPayload(String subject, String id, AvatarDto avatar) {
        Map<String, Object> payload = new HashMap<>();
        payload.put("type", "avatar.updated");
        payload.put("subject", subject);
        payload.put("id", id);
        payload.put("avatar", avatar);
        payload.put("at", System.currentTimeMillis());
        return payload;
    }

    private void publishFireAndForget(String channel, Object payload) {
        centrifugo.publish(channel, payload).subscribe(
                ok -> {},
                err -> log.warn("Avatar publish channel={} failed: {}",
                        channel, err.getMessage()));
    }
}
