package com.example.chat.chat.conversation.media;

import java.time.Instant;
import java.util.List;

/**
 * DTOs cho Feature 013 — items trong 3 section Media / File / Link
 * và Page wrapper paginated theo cursor `before = createdAt`.
 */
public final class ConversationMediaDtos {

    private ConversationMediaDtos() {}

    public record MediaItemDto(
            String messageId,
            String senderId,
            String contentType,    // "image" | "video"
            String url,
            String mime,
            Integer width,
            Integer height,
            Long durationMs,
            Instant createdAt,
            // Feature 031 — Diện lưu trữ, chỉ có giá trị trong kho cá nhân (FR-028).
            String storageClass,
            Long expiresAt
    ) {
        public MediaItemDto withStorage(String storageClass, Long expiresAt) {
            return new MediaItemDto(messageId, senderId, contentType, url, mime,
                    width, height, durationMs, createdAt, storageClass, expiresAt);
        }
    }

    public record FileItemDto(
            String messageId,
            String senderId,
            String name,
            String url,
            String mime,
            Long sizeBytes,
            Instant createdAt,
            String storageClass,
            Long expiresAt
    ) {
        public FileItemDto withStorage(String storageClass, Long expiresAt) {
            return new FileItemDto(messageId, senderId, name, url, mime, sizeBytes,
                    createdAt, storageClass, expiresAt);
        }
    }

    public record LinkItemDto(
            String messageId,
            String senderId,
            String url,
            String domain,
            String snippet,
            Instant createdAt
    ) {}

    public record VoiceItemDto(
            String messageId,
            String senderId,
            String url,
            String mime,
            Long durationMs,
            Instant createdAt,
            String storageClass,
            Long expiresAt
    ) {
        public VoiceItemDto withStorage(String storageClass, Long expiresAt) {
            return new VoiceItemDto(messageId, senderId, url, mime, durationMs,
                    createdAt, storageClass, expiresAt);
        }
    }

    /**
     * Feature 030 — Tin văn bản thuần, cho tab "Văn bản" của kho lưu trữ.
     *
     * <p>Không gồm tin có link: chúng đã thuộc tab "Liên kết", để ở cả hai chỗ
     * thì người dùng đếm nhầm và tìm hai lần cùng một thứ.
     */
    public record TextItemDto(
            String messageId,
            String senderId,
            String text,
            Instant createdAt
    ) {}

    /**
     * Page generic dùng cho các endpoint media/files/links/voices/texts.
     * {@code nextBefore} = createdAt của tin cuối nếu còn page sau; null nếu hết.
     */
    public record PageDto<T>(List<T> items, Instant nextBefore) {}
}
