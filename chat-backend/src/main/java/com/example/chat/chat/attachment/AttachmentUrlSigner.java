package com.example.chat.chat.attachment;

import com.example.chat.config.AppProperties;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;

/**
 * Feature 016 — Cấp presigned GET URL ngắn hạn cho một object key.
 *
 * <p>Ký URL là phép tính HMAC cục bộ (không round-trip sang storage) nên gọi
 * hàng loạt khi build history payload gần như miễn phí. TTL từ
 * {@code app.storage.download-url-ttl-minutes} (mặc định 15 phút).
 *
 * <p>KHÔNG log URL đã ký — query string chứa chữ ký, lộ log là lộ quyền tải.
 */
@Component
public class AttachmentUrlSigner {

    private final StorageClient storage;
    private final Duration ttl;

    public AttachmentUrlSigner(StorageClient storage, AppProperties props) {
        this.storage = storage;
        this.ttl = Duration.ofMinutes(props.storage().downloadUrlTtlMinutes());
    }

    public record SignedUrl(String url, Instant expiresAt) {}

    public SignedUrl sign(String objectKey) {
        Instant expiresAt = Instant.now().plus(ttl);
        return new SignedUrl(storage.presignGet(objectKey, ttl), expiresAt);
    }
}
