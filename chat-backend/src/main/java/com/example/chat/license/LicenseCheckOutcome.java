package com.example.chat.license;

/**
 * Kết quả một lượt kiểm tra bản quyền.
 *
 * <p>Tách khỏi hành động dừng hệ thống để phần logic kiểm tra (hết hạn, sai
 * phần cứng, lùi giờ) kiểm thử được — nếu nhánh quyết định gọi thẳng
 * {@code System.exit} thì mọi test chạm vào nó sẽ giết luôn JVM của test runner.
 */
public record LicenseCheckOutcome(LicenseStatus status, String message) {

    public static LicenseCheckOutcome ok(LicenseStatus status, String message) {
        return new LicenseCheckOutcome(status, message);
    }

    public static LicenseCheckOutcome rejected(String failureReason) {
        return new LicenseCheckOutcome(LicenseStatus.REJECTED, failureReason);
    }

    /** Hệ thống được phép tiếp tục chạy — kể cả khi đang trong thời gian ân hạn. */
    public boolean valid() {
        return status != LicenseStatus.REJECTED;
    }

    /** Lý do dừng hệ thống, hoặc {@code null} khi license còn dùng được. */
    public String failureReason() {
        return status == LicenseStatus.REJECTED ? message : null;
    }
}
