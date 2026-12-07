package com.example.chat.notification.settings;

/**
 * Ba công tắc thông báo của một người dùng, dùng chung cho mọi thiết bị của họ.
 *
 * <p>Khớp 1-1 với màn Cài đặt → tab Thông báo ở frontend
 * ({@code settings_dialog.dart}).
 */
public record UserNotificationSettings(
        boolean showNotifications,
        boolean previewMessage,
        boolean playSound) {

    /** Người dùng chưa từng đổi cài đặt → bật cả ba. */
    public static final UserNotificationSettings DEFAULT =
            new UserNotificationSettings(true, true, true);
}
