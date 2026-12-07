package com.example.chat.audit;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Feature 042 — thời hạn giữ nhật ký kiểm toán.
 *
 * <p>{@code retentionDays} có sàn {@value #MIN_RETENTION_DAYS}: quy định lưu nhật ký hệ
 * thống tối thiểu 12 tháng, nên cấu hình thấp hơn bị nâng lên thay vì làm mất dữ liệu.
 */
@ConfigurationProperties(prefix = "app.audit")
public record AuditProperties(int retentionDays) {

    static final int MIN_RETENTION_DAYS = 365;
    private static final int DEFAULT_RETENTION_DAYS = 400;

    public AuditProperties {
        if (retentionDays <= 0) {
            retentionDays = DEFAULT_RETENTION_DAYS;
        }
        retentionDays = Math.max(retentionDays, MIN_RETENTION_DAYS);
    }
}
