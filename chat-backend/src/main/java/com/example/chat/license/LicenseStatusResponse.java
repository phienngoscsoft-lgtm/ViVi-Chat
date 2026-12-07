package com.example.chat.license;

import java.time.Instant;

/**
 * Trạng thái bản quyền trả về cho client để hiển thị cảnh báo.
 *
 * @param enforced          {@code false} khi chạy từ mã nguồn — client không hiển thị gì
 * @param daysUntilExpiry   số ngày còn lại tới ngày hết hạn (0 khi đã quá hạn)
 * @param daysUntilShutdown số ngày còn lại trước khi hệ thống dừng hẳn (hết ân hạn)
 */
public record LicenseStatusResponse(
        boolean enforced,
        LicenseStatus status,
        String customerName,
        Instant expiresAt,
        Instant graceEndsAt,
        long daysUntilExpiry,
        long daysUntilShutdown,
        Integer maxUsers,
        long currentUsers) {

    public static LicenseStatusResponse notEnforced() {
        return new LicenseStatusResponse(
                false, LicenseStatus.NOT_ENFORCED, null, null, null, 0, 0, null, 0);
    }
}
