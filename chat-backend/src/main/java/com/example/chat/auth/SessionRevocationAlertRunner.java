package com.example.chat.auth;

import com.example.chat.common.task.BackgroundTaskRunner;
import com.example.chat.notification.PushNotificationService;
import com.example.chat.user.SessionRevocationReason;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.stereotype.Component;

import java.util.List;
import java.util.Map;

/**
 * Push cảnh báo bảo mật tới các máy vừa bị thu hồi phiên — vì mật khẩu đổi (mọi máy),
 * hoặc vì tài khoản đăng nhập máy mới vượt giới hạn thiết bị (máy bị đẩy ra).
 *
 * <p>Nếu mật khẩu bị người khác đổi, chủ tài khoản chỉ thấy mình bị văng ra mà không
 * hiểu vì sao — lời báo này cho họ biết ngay để báo quản trị viên.
 *
 * <p>Nhắm theo danh sách token chụp lại <b>trước</b> khi {@link SessionRevoker} gỡ
 * chúng khỏi DB: gửi theo người dùng lúc này thì không còn máy nào để gửi. Chạy qua
 * hàng đợi tác vụ nền nên chỉ đi khi thao tác thu hồi đã commit, và gọi FCM không
 * giữ request của người đổi mật khẩu.
 *
 * <p>Chỉ tới được Android và iOS — desktop/web không có FCM, những máy đó biết
 * chuyện qua màn "phiên đã kết thúc" ở lần gọi API kế tiếp.
 */
@Component
public class SessionRevocationAlertRunner implements BackgroundTaskRunner {

    public static final String TASK_TYPE = "SESSION_REVOCATION_ALERT";

    /** Loại push — client vẽ như một thông báo thường, bấm vào thì mở app. */
    static final String PUSH_TYPE = "security_alert";

    private final PushNotificationService pushNotificationService;
    private final ObjectMapper objectMapper;

    public SessionRevocationAlertRunner(PushNotificationService pushNotificationService,
                                        ObjectMapper objectMapper) {
        this.pushNotificationService = pushNotificationService;
        this.objectMapper = objectMapper;
    }

    /**
     * @param deviceTokens token FCM của các máy vừa bị gỡ
     * @param reason       vì sao phiên bị thu hồi — quyết định lời báo
     */
    public record Payload(List<String> deviceTokens, SessionRevocationReason reason) {}

    @Override
    public String getTaskType() {
        return TASK_TYPE;
    }

    @Override
    public void run(String payloadJson) throws Exception {
        Payload payload = objectMapper.readValue(payloadJson, Payload.class);
        Alert alert = alertFor(payload.reason());
        pushNotificationService.sendDeviceBroadcast(
                payload.deviceTokens(),
                alert.title(),
                alert.body(),
                Map.of("type", PUSH_TYPE, "reason", payload.reason().name()));
    }

    /**
     * Máy của chính người vừa đổi mật khẩu cũng nhận lời báo này (không phân biệt được
     * máy nào ở phía máy chủ), nên câu chữ phải đúng cho cả hai phía: người đổi đọc như
     * một lời xác nhận, người bị đổi trộm đọc như một lời cảnh báo.
     */
    static Alert alertFor(SessionRevocationReason reason) {
        if (reason == SessionRevocationReason.DEVICE_LIMIT_REACHED) {
            // Chỉ tới đúng máy bị đẩy ra — máy vừa đăng nhập không nhận lời báo này.
            return new Alert("Đã đăng xuất khỏi thiết bị này",
                    "Tài khoản của bạn vừa đăng nhập trên một thiết bị khác nên thiết bị này "
                            + "đã bị đăng xuất.");
        }
        if (reason == SessionRevocationReason.PASSWORD_RESET) {
            return new Alert("Mật khẩu đã được đặt lại",
                    "Quản trị viên vừa đặt lại mật khẩu của bạn nên thiết bị này đã bị đăng xuất. "
                            + "Đăng nhập lại bằng mật khẩu mới.");
        }
        return new Alert("Mật khẩu vừa được thay đổi",
                "Mật khẩu tài khoản của bạn vừa được đổi. "
                        + "Nếu không phải bạn, hãy báo quản trị viên ngay.");
    }

    record Alert(String title, String body) {}
}
