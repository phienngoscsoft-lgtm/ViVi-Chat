package com.example.chat.auth;

import com.example.chat.notification.PushNotificationService;
import com.example.chat.user.SessionRevocationReason;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Map;

import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;

@DisplayName("Push cảnh báo sau khi thu hồi phiên (SessionRevocationAlertRunner)")
class SessionRevocationAlertRunnerTest {

    private static final List<String> REMOVED_DEVICE_TOKENS = List.of("fcm-alice-phone", "fcm-alice-tablet");

    private final ObjectMapper objectMapper = new ObjectMapper();
    private PushNotificationService pushNotificationService;
    private SessionRevocationAlertRunner runner;

    @BeforeEach
    void setUp() {
        pushNotificationService = mock(PushNotificationService.class);
        runner = new SessionRevocationAlertRunner(pushNotificationService, objectMapper);
    }

    @Test
    @DisplayName("Chính chủ đổi mật khẩu → báo tới đúng các máy vừa gỡ, khuyên báo quản trị viên nếu không phải mình")
    void passwordChanged_alertsRemovedDevicesAboutPossibleTakeover() throws Exception {
        runner.run(payloadJson(SessionRevocationReason.PASSWORD_CHANGED));

        verify(pushNotificationService).sendDeviceBroadcast(
                eq(REMOVED_DEVICE_TOKENS),
                eq("Mật khẩu vừa được thay đổi"),
                contains("Nếu không phải bạn"),
                eq(Map.of("type", "security_alert", "reason", "PASSWORD_CHANGED")));
    }

    @Test
    @DisplayName("Admin đặt lại mật khẩu → lời báo hướng dẫn đăng nhập bằng mật khẩu mới")
    void passwordReset_alertsToSignInWithNewPassword() throws Exception {
        runner.run(payloadJson(SessionRevocationReason.PASSWORD_RESET));

        verify(pushNotificationService).sendDeviceBroadcast(
                eq(REMOVED_DEVICE_TOKENS),
                eq("Mật khẩu đã được đặt lại"),
                contains("mật khẩu mới"),
                eq(Map.of("type", "security_alert", "reason", "PASSWORD_RESET")));
    }

    @Test
    @DisplayName("Máy bị đẩy ra vì vượt giới hạn thiết bị → lời báo nói rõ tài khoản vừa đăng nhập máy khác")
    void deviceLimitReached_alertsEvictedDevice() throws Exception {
        runner.run(payloadJson(SessionRevocationReason.DEVICE_LIMIT_REACHED));

        verify(pushNotificationService).sendDeviceBroadcast(
                eq(REMOVED_DEVICE_TOKENS),
                eq("Đã đăng xuất khỏi thiết bị này"),
                contains("thiết bị khác"),
                eq(Map.of("type", "security_alert", "reason", "DEVICE_LIMIT_REACHED")));
    }

    private String payloadJson(SessionRevocationReason reason) throws Exception {
        return objectMapper.writeValueAsString(
                new SessionRevocationAlertRunner.Payload(REMOVED_DEVICE_TOKENS, reason));
    }
}
