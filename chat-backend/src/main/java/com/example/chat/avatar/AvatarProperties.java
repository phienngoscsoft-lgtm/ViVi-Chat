package com.example.chat.avatar;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.time.Duration;

/**
 * Feature 015 — Avatar config.
 *
 * <p>Tách khỏi {@code AppProperties} vì avatar là module riêng và dùng bucket
 * khác với attachments (Feature 008). MinIO endpoint/credentials reuse từ
 * {@code AppProperties.Storage}.
 *
 * @param bucket            Tên bucket public-read chứa avatar object (mặc định "avatars").
 * @param publicBaseUrl     Prefix URL mà client tải về — phải khớp domain MinIO/CDN public.
 *                          Ví dụ dev: {@code http://localhost:9000/avatars}.
 * @param maxBytes          Giới hạn file gốc (FR-004: 5 MB = 5_242_880).
 * @param gc                Cấu hình GC job xoá object cũ sau grace-period.
 */
@ConfigurationProperties(prefix = "app.avatar")
public record AvatarProperties(
        String bucket,
        String publicBaseUrl,
        long maxBytes,
        Gc gc
) {
    public record Gc(Duration gracePeriod, String cron) {}
}
