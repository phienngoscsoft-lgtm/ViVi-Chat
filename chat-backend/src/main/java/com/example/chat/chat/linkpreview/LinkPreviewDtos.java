package com.example.chat.chat.linkpreview;

/**
 * Feature 017 — DTO cho rich link preview.
 *
 * Mọi field nullable: fetch lỗi → 4 field null, FE fallback URL plain.
 * Set bởi {@link LinkPreviewFetcher} từ Open Graph meta (og:title,
 * og:description, og:image, og:site_name); fallback {@code <title>} cho title.
 */
public final class LinkPreviewDtos {

    private LinkPreviewDtos() {}

    public record LinkPreviewMetadata(
            String title,
            String description,
            String imageUrl,
            String siteName
    ) {
        public boolean isEmpty() {
            return title == null && description == null
                    && imageUrl == null && siteName == null;
        }
    }

    /** Snapshot trả ra client (HTTP response + realtime event). */
    public record LinkPreviewRef(
            String url,
            String title,
            String description,
            String imageUrl,
            String siteName
    ) {}

    /**
     * Realtime event publish qua kênh DM khi fetcher hoàn tất.
     * Client áp dụng: tìm message theo {@code messageId} → swap card render.
     */
    public record LinkPreviewUpdatedEvent(
            String type,        // luôn = "message.link_preview.updated"
            String messageId,
            LinkPreviewRef preview
    ) {
        public static LinkPreviewUpdatedEvent of(String messageId, LinkPreviewRef preview) {
            return new LinkPreviewUpdatedEvent(
                    "message.link_preview.updated", messageId, preview);
        }
    }
}
