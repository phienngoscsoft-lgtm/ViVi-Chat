package com.example.chat.chat.conversation.search;

import java.time.Instant;
import java.util.List;

/**
 * DTOs cho Feature 018 — Search-in-Conversation.
 *
 * <p>Endpoint {@code GET /api/chat/dm/{peerId}/search} trả {@link SearchPage}
 * với cursor pagination theo {@code createdAt}.
 */
public final class MessageSearchDtos {

    private MessageSearchDtos() {}

    /** Phạm vi search: text (lọc theo `messages.text`) hoặc file (lọc theo `attachment_name`). */
    public enum SearchScope {
        TEXT, FILE;

        public static SearchScope fromString(String raw) {
            if (raw == null || raw.isBlank()) return TEXT;
            return switch (raw.toLowerCase(java.util.Locale.ROOT)) {
                case "file" -> FILE;
                case "text" -> TEXT;
                default -> TEXT;
            };
        }
    }

    /**
     * Một kết quả search. Tuỳ {@code contentType}:
     * <ul>
     *   <li>{@code "text"}: {@code text} non-null, các field attachment null</li>
     *   <li>{@code "file"}: {@code attachment*} non-null, {@code text} có thể null</li>
     * </ul>
     * FE tự cắt snippet + highlight keyword từ {@code text} hoặc {@code attachmentName}.
     */
    public record SearchHitDto(
            String messageId,
            String senderId,
            String contentType,
            String text,
            String attachmentName,
            String attachmentUrl,
            String attachmentMime,
            Long attachmentSize,
            Instant createdAt
    ) {}

    /**
     * Page generic dùng cursor pagination. {@code nextBefore} = {@code createdAt}
     * của hit cuối nếu còn page sau; null nếu hết.
     */
    public record SearchPage<T>(List<T> items, Instant nextBefore) {}
}
