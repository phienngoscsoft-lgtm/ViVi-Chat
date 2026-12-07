package com.example.chat.notification.voip;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Thông tin để backend tự gọi APNs gửi push VoIP (PushKit) tới iPhone.
 *
 * <p>FCM không chuyển được loại push này, nên ngoài tài khoản Firebase backend còn
 * cần đúng APNs Auth Key ({@code .p8}) của tài khoản Apple Developer đã ký app.
 *
 * @param keyBase64     nội dung file {@code .p8}, mã hoá base64 để nằm gọn trên một
 *                      dòng biến môi trường
 * @param keyId         Key ID của file {@code .p8} (10 ký tự, xem trên Apple Developer)
 * @param teamId        Team ID của tài khoản Apple Developer
 * @param bundleId      bundle identifier của app iOS; topic VoIP là {@code <bundleId>.voip}
 * @param sandbox       {@code true} khi phần lớn máy chạy bản cài từ Xcode (token sandbox).
 *                      Chỉ quyết định thử máy chủ nào TRƯỚC — xem {@link ApnsVoipClient}
 * @param productionUrl máy chủ APNs cho bản TestFlight / App Store
 * @param sandboxUrl    máy chủ APNs cho bản cài từ Xcode
 */
@ConfigurationProperties(prefix = "app.apns")
public record ApnsProperties(
        String keyBase64,
        String keyId,
        String teamId,
        String bundleId,
        boolean sandbox,
        String productionUrl,
        String sandboxUrl
) {
    private static final String VOIP_TOPIC_SUFFIX = ".voip";

    /** Thiếu bất kỳ mục nào thì coi như chưa cấu hình: backend chạy bình thường, chỉ không gửi push VoIP. */
    public boolean isConfigured() {
        return hasText(keyBase64) && hasText(keyId) && hasText(teamId) && hasText(bundleId);
    }

    public String voipTopic() {
        return bundleId + VOIP_TOPIC_SUFFIX;
    }

    /** Máy chủ thử trước, theo {@link #sandbox}. */
    public String primaryUrl() {
        return sandbox ? sandboxUrl : productionUrl;
    }

    /** Máy chủ còn lại — dùng khi máy chủ thử trước không nhận ra token. */
    public String fallbackUrl() {
        return sandbox ? productionUrl : sandboxUrl;
    }

    private static boolean hasText(String value) {
        return value != null && !value.isBlank();
    }
}
