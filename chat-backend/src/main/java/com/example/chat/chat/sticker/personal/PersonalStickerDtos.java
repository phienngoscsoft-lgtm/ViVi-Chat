package com.example.chat.chat.sticker.personal;

import com.example.chat.chat.sticker.StickerDtos;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

import java.util.List;

/** Feature 039 — DTO REST của "Sticker của tôi" (contracts/personal-stickers-api.yaml). */
public final class PersonalStickerDtos {
    private PersonalStickerDtos() {}

    /**
     * Hạn mức hiện tại — ứng dụng dùng để báo "đã đủ" / "hết lượt" TRƯỚC khi người dùng
     * mất công chọn và cắt ảnh (FR-022).
     */
    public record Quota(int maxActive, int activeCount, int dailyLimit, int usedToday) {}

    /** GET /api/stickers/mine — sticker đang có, mới thêm/khôi phục trước. */
    public record ListResponse(List<StickerDtos.StickerRef> items, Quota quota) {}

    /**
     * Kết quả tạo / lưu. {@code alreadyInCollection = true}: sticker cùng ảnh đã có sẵn
     * (tạo lặp do mạng, hoặc lưu lại lần nữa) — không trừ lượt.
     */
    public record SaveResponse(StickerDtos.StickerRef sticker, boolean alreadyInCollection, Quota quota) {}

    /** POST /api/stickers/mine/from-message. */
    public record SaveFromMessageRequest(@NotBlank @Size(max = 64) String messageId) {}
}
