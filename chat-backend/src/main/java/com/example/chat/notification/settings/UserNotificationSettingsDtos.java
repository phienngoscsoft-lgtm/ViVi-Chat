package com.example.chat.notification.settings;

import jakarta.validation.constraints.NotNull;

public final class UserNotificationSettingsDtos {

    private UserNotificationSettingsDtos() {}

    /**
     * Client luôn gửi đủ ba công tắc (PUT là thay toàn bộ, không patch từng
     * phần) — thiếu field là lỗi tích hợp chứ không phải "giữ nguyên giá trị cũ",
     * nên dùng {@code Boolean} + {@code @NotNull} để phân biệt với {@code false}.
     */
    public record UpdateRequest(
            @NotNull Boolean showNotifications,
            @NotNull Boolean previewMessage,
            @NotNull Boolean playSound) {

        public UserNotificationSettings toSettings() {
            return new UserNotificationSettings(showNotifications, previewMessage, playSound);
        }
    }

    public record SettingsResponse(
            boolean showNotifications,
            boolean previewMessage,
            boolean playSound) {

        public static SettingsResponse from(UserNotificationSettings settings) {
            return new SettingsResponse(
                    settings.showNotifications(),
                    settings.previewMessage(),
                    settings.playSound());
        }
    }
}
