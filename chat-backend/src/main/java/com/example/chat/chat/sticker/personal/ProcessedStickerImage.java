package com.example.chat.chat.sticker.personal;

/**
 * Feature 039 — Ảnh sticker sau xử lý, sẵn sàng lưu kho.
 *
 * @param bytes     PNG (có điểm ảnh trong suốt) hoặc JPEG (không có), ≤ output-max-bytes
 * @param sha256Hex định danh nội dung — cùng ảnh nguồn qua cùng bộ xử lý luôn ra cùng hash
 */
public record ProcessedStickerImage(
        byte[] bytes,
        String mime,
        int width,
        int height,
        String sha256Hex
) {
    static final String MIME_PNG = "image/png";
    static final String MIME_JPEG = "image/jpeg";

    public String fileExtension() {
        return MIME_PNG.equals(mime) ? "png" : "jpg";
    }
}
