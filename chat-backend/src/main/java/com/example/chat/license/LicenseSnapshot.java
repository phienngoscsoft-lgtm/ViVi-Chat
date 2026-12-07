package com.example.chat.license;

import java.time.Instant;

/**
 * Thông tin bản quyền của lần kiểm tra thành công gần nhất, phục vụ endpoint
 * trạng thái để client hiển thị cảnh báo cho người dùng.
 *
 * @param graceEndsAt thời điểm hệ thống sẽ dừng nếu không gia hạn; {@code null}
 *                    khi license không có hạn dùng
 */
public record LicenseSnapshot(
        LicenseStatus status,
        String customerName,
        Instant expiresAt,
        Instant graceEndsAt,
        Integer maxUsers) {
}
