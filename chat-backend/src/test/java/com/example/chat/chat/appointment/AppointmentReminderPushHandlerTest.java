package com.example.chat.chat.appointment;

import com.example.chat.notification.PushNotificationService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.*;

@DisplayName("AppointmentReminderPushHandler — push nhắc hẹn tới giờ")
class AppointmentReminderPushHandlerTest {

    private PushNotificationService pushNotificationService;
    private AppointmentReminderPushHandler handler;

    @BeforeEach
    void setUp() {
        pushNotificationService = mock(PushNotificationService.class);
        handler = new AppointmentReminderPushHandler(pushNotificationService);
    }

    @Test
    @DisplayName("Chỉ nhận eventType 'appointment.reminder'")
    void supportsOnlyReminder() {
        assertThat(handler.supports("appointment.reminder")).isTrue();
        assertThat(handler.supports("message")).isFalse();
    }

    @Test
    @DisplayName("Có nhiều recipient → mỗi người nhận đúng 1 push title '⏰ Nhắc hẹn' + nội dung")
    void reminder_pushesEachRecipient() {
        // given
        handler.handle("chat:dm:u1_u2", Map.of(
                "type", "appointment.reminder",
                "appointmentId", "ap_1",
                "title", "Họp dự án",
                "recipients", List.of(
                        Map.of("userId", "u1", "chatId", "u2", "isRoom", "false"),
                        Map.of("userId", "u2", "chatId", "u1", "isRoom", "false"))));

        // then
        verify(pushNotificationService, times(1)).sendPushNotification(
                eq("u1"), eq("⏰ Nhắc hẹn"), eq("Họp dự án"), any());
        verify(pushNotificationService, times(1)).sendPushNotification(
                eq("u2"), eq("⏰ Nhắc hẹn"), eq("Họp dự án"), any());
    }

    @Test
    @DisplayName("recipient thiếu userId → bỏ qua, không gửi push cho mục đó")
    void reminder_skipsRecipientWithoutUserId() {
        handler.handle("chat:dm:u1_u2", Map.of(
                "type", "appointment.reminder",
                "title", "Họp",
                "recipients", List.of(Map.of("chatId", "u2", "isRoom", "false"))));

        verify(pushNotificationService, never()).sendPushNotification(any(), any(), any(), any());
    }

    @Test
    @DisplayName("recipient có contextName → title ghép '⏰ Nhắc hẹn · <tên nhóm/người>'")
    void reminder_withContextName_appendsToTitle() {
        handler.handle("chat:room:r1", Map.of(
                "type", "appointment.reminder",
                "title", "Họp dự án",
                "recipients", List.of(
                        Map.of("userId", "u1", "chatId", "r1", "isRoom", "true", "contextName", "Team Backend"))));

        verify(pushNotificationService, times(1)).sendPushNotification(
                eq("u1"), eq("⏰ Nhắc hẹn · Team Backend"), eq("Họp dự án"), any());
    }

    @Test
    @DisplayName("recipient có avatarUrl → data push mang avatarUrl để thông báo hiện mặt hội thoại thay vì icon app")
    void reminder_withAvatarUrl_forwardsAvatarUrlInData() {
        handler.handle("chat:room:r1", Map.of(
                "type", "appointment.reminder",
                "appointmentId", "ap_1",
                "title", "Họp dự án",
                "recipients", List.of(Map.of(
                        "userId", "u1", "chatId", "r1", "isRoom", "true",
                        "contextName", "Team Backend",
                        "avatarUrl", "http://cdn/avatars/room/k1/64.png"))));

        verify(pushNotificationService).sendPushNotification(eq("u1"), any(), any(), argThat(data ->
                "http://cdn/avatars/room/k1/64.png".equals(data.get("avatarUrl"))
                        && "appointment".equals(data.get("type"))));
    }

    @Test
    @DisplayName("recipient không có avatarUrl (hội thoại chưa đặt avatar) → data không có key avatarUrl")
    void reminder_withoutAvatarUrl_omitsAvatarUrlKey() {
        handler.handle("chat:room:r1", Map.of(
                "type", "appointment.reminder",
                "appointmentId", "ap_1",
                "title", "Họp dự án",
                "recipients", List.of(Map.of("userId", "u1", "chatId", "r1", "isRoom", "true"))));

        verify(pushNotificationService).sendPushNotification(eq("u1"), any(), any(), argThat(data ->
                !data.containsKey("avatarUrl")));
    }

    @Test
    @DisplayName("recipient chưa có contextName (event cũ) → title fallback về '⏰ Nhắc hẹn'")
    void reminder_withoutContextName_fallsBackToPlainTitle() {
        handler.handle("chat:dm:u1_u2", Map.of(
                "type", "appointment.reminder",
                "title", "Họp dự án",
                "recipients", List.of(Map.of("userId", "u1", "chatId", "u2", "isRoom", "false"))));

        verify(pushNotificationService, times(1)).sendPushNotification(
                eq("u1"), eq("⏰ Nhắc hẹn"), eq("Họp dự án"), any());
    }
}
