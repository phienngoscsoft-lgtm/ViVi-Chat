package com.example.chat.chat.sticker;

import java.util.List;

/**
 * Feature 011 — DTO cho catalog + realtime sticker reference. Tách khỏi
 * {@link com.example.chat.chat.dm.DmDtos} vì sticker là entity độc lập;
 * DmDtos chỉ import {@link StickerRef} khi serialize tin nhắn sticker.
 */
public final class StickerDtos {
    private StickerDtos() {}

    /** Summary 1 pack — trả ở list catalog. */
    public record StickerPackSummary(
            String id,
            String slug,
            String name,
            String coverUrl,
            int stickerCount,
            int sortOrder,
            int version
    ) {}

    /**
     * Detail 1 sticker — đủ field cho FE render bubble + picker grid.
     *
     * <p>Feature 039 — {@code personal}: sticker cá nhân hay sticker hệ thống. Ứng dụng
     * chỉ cần biết loại (để hiện "Lưu thành sticker"), không cần biết chủ là ai.
     */
    public record StickerRef(
            String id,
            String url,
            String mime,
            int width,
            int height,
            boolean personal
    ) {}

    /** Response GET /api/stickers/packs. */
    public record PackListResponse(List<StickerPackSummary> items) {}

    /** Response GET /api/stickers/packs/{id}. */
    public record PackDetailResponse(
            StickerPackSummary pack,
            List<StickerRef> stickers
    ) {}
}
