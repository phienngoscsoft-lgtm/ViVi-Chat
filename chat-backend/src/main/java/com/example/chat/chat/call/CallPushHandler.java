package com.example.chat.chat.call;

import com.example.chat.common.outbox.PushNotificationHandler;
import com.example.chat.notification.PushNotificationService;
import com.example.chat.notification.voip.VoipPushService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;
import java.util.HashMap;
import java.util.Map;

/**
 * Feature 018 — Đẩy FCM cho sự kiện cuộc gọi để thiết bị Android đổ chuông khi
 * app không mở (kill/background). Consumer mới của các sự kiện outbox
 * {@code call.invite}/{@code call.ring.stop} sẵn có từ 017 — KHÔNG đụng vòng
 * đời cuộc gọi ({@link CallLifecycleService} giữ nguyên, FR-010/018).
 *
 * <p>Push là data-only (title/body null → không notification block, app tự vẽ
 * UI cuộc gọi native) với payload tối thiểu theo contracts/call-push.md —
 * không mang nội dung nào ngoài mức cần hiển thị (FR-008/018).
 *
 * <p>iPhone nhận thêm lời mời qua push VoIP: đó là kênh duy nhất iOS chịu đánh thức
 * một app đã tắt. Lệnh hủy chuông thì KHÔNG đi kênh VoIP — iOS buộc mỗi push VoIP phải
 * hiện một cuộc gọi đến, nên hủy bằng VoIP sẽ làm máy nháy thêm một cuộc gọi ma.
 */
@Component
public class CallPushHandler implements PushNotificationHandler {

    static final String EVENT_CALL_INVITE = "call.invite";
    static final String EVENT_CALL_RING_STOP = "call.ring.stop";

    static final String PUSH_TYPE_CALL_INVITE = "call_invite";
    static final String PUSH_TYPE_CALL_CANCEL = "call_cancel";

    /** Khoá chỉ có trong push VoIP: UUID mà CallKit dùng để gọi tên cuộc gọi này. */
    static final String VOIP_CALL_UUID_KEY = "callUuid";

    private static final String SYSTEM_CHANNEL_PREFIX = "system:";

    private static final Logger log = LoggerFactory.getLogger(CallPushHandler.class);

    private final PushNotificationService pushNotificationService;
    private final VoipPushService voipPushService;
    private final Duration ringTimeout;

    public CallPushHandler(PushNotificationService pushNotificationService,
                           VoipPushService voipPushService,
                           CallProperties callProperties) {
        this.pushNotificationService = pushNotificationService;
        this.voipPushService = voipPushService;
        this.ringTimeout = Duration.ofSeconds(callProperties.ringTimeoutSeconds());
    }

    @Override
    public boolean supports(String eventType) {
        return EVENT_CALL_INVITE.equals(eventType) || EVENT_CALL_RING_STOP.equals(eventType);
    }

    @Override
    public void handle(String channel, Map<String, Object> payload) {
        // call.invite / call.ring.stop chỉ publish lên kênh cá nhân system:{userId};
        // kênh khác không xác định được người nhận push → bỏ qua.
        if (!channel.startsWith(SYSTEM_CHANNEL_PREFIX)) {
            return;
        }
        String recipientId = channel.substring(SYSTEM_CHANNEL_PREFIX.length());
        String eventType = (String) payload.get("type");

        if (!EVENT_CALL_INVITE.equals(eventType)) {
            pushNotificationService.sendCallSignalPush(recipientId, cancelData(payload));
            return;
        }
        Map<String, String> invite = inviteData(payload);
        // iPhone trước: push VoIP gửi đi không chờ, còn FCM chờ phản hồi rồi mới trả về.
        sendVoipInvite(recipientId, invite);
        pushNotificationService.sendCallSignalPush(recipientId, invite);
    }

    private void sendVoipInvite(String recipientId, Map<String, String> invite) {
        if (!voipPushService.isEnabled()) {
            return;
        }
        var voipInvite = new HashMap<>(invite);
        try {
            voipInvite.put(VOIP_CALL_UUID_KEY, CallKitUuid.fromCallId(invite.get("callId")));
        } catch (IllegalArgumentException e) {
            // Thiếu UUID thì iPhone không báo được cuộc gọi cho CallKit; push FCM bên dưới
            // vẫn đi nên app đang mở vẫn đổ chuông.
            log.warn("Bỏ push VoIP: {}", e.getMessage());
            return;
        }
        voipPushService.sendToUser(recipientId, voipInvite, ringDeadline(invite));
    }

    /** Hết giờ đổ chuông thì push tới muộn chỉ còn làm máy reo cho một cuộc đã nhỡ. */
    private Instant ringDeadline(Map<String, String> invite) {
        Instant invitedAt;
        try {
            invitedAt = Instant.ofEpochMilli(Long.parseLong(invite.get("at")));
        } catch (NumberFormatException e) {
            invitedAt = Instant.now();
        }
        return invitedAt.plus(ringTimeout);
    }

    /** Payload push mời gọi — contracts/call-push.md mục 1. */
    private static Map<String, String> inviteData(Map<String, Object> payload) {
        var data = new HashMap<String, String>();
        data.put("type", PUSH_TYPE_CALL_INVITE);
        data.put("callId", asString(payload.get("callId")));
        data.put("conversationId", asString(payload.get("conversationId")));
        data.put("isRoom", asString(payload.get("isRoom")));
        data.put("mediaType", asString(payload.get("mediaType")));
        data.put("at", asString(payload.get("at")));
        // Tên nhóm — UI cuộc gọi native chỉ có payload này để biết cuộc gọi đến từ
        // nhóm nào (chỉ có với cuộc gọi nhóm; DM không đính khoá này).
        Object conversationName = payload.get("conversationName");
        if (conversationName != null) {
            data.put("conversationName", conversationName.toString());
        }

        if (payload.get("initiator") instanceof Map<?, ?> initiator) {
            data.put("callerName", asString(initiator.get("displayName")));
            Object avatarUrl = initiator.get("avatarUrl");
            if (avatarUrl != null) {
                data.put("callerAvatarUrl", avatarUrl.toString());
            }
        }
        return data;
    }

    /** Payload push hủy chuông — contracts/call-push.md mục 2. */
    private static Map<String, String> cancelData(Map<String, Object> payload) {
        var data = new HashMap<String, String>();
        data.put("type", PUSH_TYPE_CALL_CANCEL);
        data.put("callId", asString(payload.get("callId")));
        data.put("reason", asString(payload.get("reason")));
        return data;
    }

    /** FCM data map yêu cầu String; số (epoch ms) và boolean serialize qua toString. */
    private static String asString(Object value) {
        return value != null ? value.toString() : "";
    }
}
