package com.example.chat.chat.appointment;

import com.example.chat.common.outbox.PushNotificationHandler;
import com.example.chat.notification.PushNotificationService;
import org.springframework.stereotype.Component;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Đẩy push nhắc hẹn tới giờ (loại {@code appointment.reminder}) cho đúng danh sách người
 * nhận đã được {@link AppointmentScheduler} tính sẵn theo cấu hình {@code remindAll}.
 * Mỗi recipient mang sẵn {@code chatId}/{@code isRoom}/{@code contextName} để client điều
 * hướng đúng hội thoại và để title push nêu rõ nhóm/người liên quan (vd "⏰ Nhắc hẹn · Team Backend").
 */
@Component
public class AppointmentReminderPushHandler implements PushNotificationHandler {

    private static final String EVENT_TYPE = "appointment.reminder";
    private static final String NOTIFICATION_TITLE_PREFIX = "⏰ Nhắc hẹn";
    private static final String CONTEXT_SEPARATOR = " · ";

    private final PushNotificationService pushNotificationService;

    public AppointmentReminderPushHandler(PushNotificationService pushNotificationService) {
        this.pushNotificationService = pushNotificationService;
    }

    @Override
    public boolean supports(String eventType) {
        return EVENT_TYPE.equals(eventType);
    }

    @Override
    public void handle(String channel, Map<String, Object> payload) {
        String appointmentTitle = (String) payload.get("title");
        String appointmentId = String.valueOf(payload.get("appointmentId"));
        Object rawRecipients = payload.get("recipients");
        List<?> recipients = rawRecipients instanceof List<?> l ? l : List.of();

        for (Object item : recipients) {
            if (!(item instanceof Map<?, ?> recipient)) {
                continue;
            }
            String recipientId = (String) recipient.get("userId");
            if (recipientId == null) {
                continue;
            }
            // `appointmentId` để client đặt id thông báo riêng: nếu vẫn dẫn xuất từ
            // chatId như push tin nhắn thì nhắc hẹn và tin nhắn của cùng hội thoại
            // ghi đè lẫn nhau, chỉ còn lại cái tới sau.
            Map<String, String> data = new HashMap<>();
            data.put("chatId", String.valueOf(recipient.get("chatId")));
            data.put("isRoom", String.valueOf(recipient.get("isRoom")));
            data.put("appointmentId", appointmentId);
            data.put("type", "appointment");
            // Avatar hội thoại (nhóm / người còn lại) do AppointmentScheduler tính sẵn.
            // Thiếu thì client vẽ icon app; có thì Android dùng làm largeIcon, iOS
            // nhờ nó mà bật mutable-content để Notification Service Extension tải ảnh.
            if (recipient.get("avatarUrl") instanceof String avatarUrl) {
                data.put("avatarUrl", avatarUrl);
            }
            String notificationTitle = buildNotificationTitle((String) recipient.get("contextName"));
            pushNotificationService.sendPushNotification(recipientId, notificationTitle, appointmentTitle, data);
        }
    }

    /** Title push: nhãn cố định, kèm tên nhóm/người liên quan nếu biết (recipient cũ chưa có thì bỏ qua). */
    private String buildNotificationTitle(String contextName) {
        if (contextName == null || contextName.isBlank()) {
            return NOTIFICATION_TITLE_PREFIX;
        }
        return NOTIFICATION_TITLE_PREFIX + CONTEXT_SEPARATOR + contextName;
    }
}
