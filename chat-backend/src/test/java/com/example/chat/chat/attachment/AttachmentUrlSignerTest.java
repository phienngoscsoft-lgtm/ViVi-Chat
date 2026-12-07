package com.example.chat.chat.attachment;

import com.example.chat.config.AppProperties;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.time.Instant;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Feature 016 — Unit test cho {@link AttachmentUrlSigner}. Fake StorageClient
 * ghi lại TTL nhận được để verify signer truyền đúng config.
 */
class AttachmentUrlSignerTest {

    private static AppProperties propsWithTtlMinutes(int ttlMinutes) {
        var storageCfg = new AppProperties.Storage(
                "http://localhost:9000", "us-east-1", "chat-attachments",
                "minioadmin", "minioadmin",
                "http://localhost:9000/chat-attachments",
                10, 25, 50, 10, ttlMinutes, 5);
        return new AppProperties(
                new AppProperties.Jwt("test-jwt-secret-32-bytes-long-enough-aaaaaaaa", 60, 30, 5),
                new AppProperties.Cors(List.of()),
                AppProperties.defaultMessageActions(),
                AppProperties.defaultTyping(),
                storageCfg,
                new AppProperties.ReadReceipts(50));
    }

    /** Fake ghi lại TTL — chỉ presignGet có ý nghĩa trong test này. */
    private static class TtlRecordingStorage implements StorageClient {
        @Override
        public java.io.InputStream open(String objectKey) {
            throw new UnsupportedOperationException();
        }

        Duration lastTtl;

        @Override
        public void upload(String objectKey, java.io.InputStream content, long size, String contentType) {
            throw new UnsupportedOperationException();
        }

        @Override
        public String presignGet(String objectKey, Duration ttl) {
            this.lastTtl = ttl;
            return "http://localhost:9000/chat-attachments/" + objectKey + "?X-Amz-Signature=abc";
        }

        @Override
        public String upload(String objectKey, byte[] bytes, String contentType) { return null; }
        @Override
        public String generatePresignedUrl(String objectKey, String contentType) { return null; }
        @Override
        public void delete(String objectKey) {}
        @Override
        public java.util.OptionalLong headObjectSize(String objectKey) { return java.util.OptionalLong.empty(); }
        @Override
        public byte[] readFirstBytes(String objectKey, int maxBytes) { return null; }
    }

    @Test
    @DisplayName("Ký URL với TTL từ config → URL chứa object key, expiresAt = now + TTL")
    void shouldSignWithConfiguredTtl_whenSigning() {
        var storage = new TtlRecordingStorage();
        var signer = new AttachmentUrlSigner(storage, propsWithTtlMinutes(15));

        Instant before = Instant.now();
        var signed = signer.sign("img/2026/07/att_x.png");
        Instant after = Instant.now();

        assertThat(storage.lastTtl).isEqualTo(Duration.ofMinutes(15));
        assertThat(signed.url()).contains("img/2026/07/att_x.png");
        assertThat(signed.expiresAt())
                .as("expiresAt phải nằm trong khoảng [before+15', after+15']")
                .isAfterOrEqualTo(before.plus(Duration.ofMinutes(15)))
                .isBeforeOrEqualTo(after.plus(Duration.ofMinutes(15)));
    }

    @Test
    @DisplayName("Config TTL <= 0 → fallback mặc định 15 phút (compact constructor)")
    void shouldFallbackTo15Minutes_whenTtlConfigInvalid() {
        var storage = new TtlRecordingStorage();
        var signer = new AttachmentUrlSigner(storage, propsWithTtlMinutes(0));

        signer.sign("file/2026/07/att_y.pdf");

        assertThat(storage.lastTtl).isEqualTo(Duration.ofMinutes(15));
    }
}
