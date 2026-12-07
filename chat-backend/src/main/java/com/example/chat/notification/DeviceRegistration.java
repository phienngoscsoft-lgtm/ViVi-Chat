package com.example.chat.notification;

/**
 * Một máy xin nhận push.
 *
 * @param token      token FCM — danh tính của máy trong bảng {@code device_tokens}
 * @param platform   {@code android} hoặc {@code ios}
 * @param appVersion versionCode của bản app trên máy; {@code null} với bản app cũ
 * @param voipToken  token PushKit (VoIP); chỉ iPhone mới có
 */
public record DeviceRegistration(String token, String platform, Integer appVersion, String voipToken) {

    private static final String PLATFORM_IOS = "ios";

    /** Chỉ iPhone mới đổ chuông qua kênh VoIP; token gửi kèm từ nền tảng khác bị bỏ qua. */
    public boolean hasVoipToken() {
        return PLATFORM_IOS.equals(platform) && voipToken != null && !voipToken.isBlank();
    }
}
