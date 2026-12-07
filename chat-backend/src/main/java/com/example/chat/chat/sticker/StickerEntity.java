package com.example.chat.chat.sticker;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

/**
 * Feature 011 — 1 sticker thuộc 1 pack. Asset bitmap (PNG/WebP/GIF) lưu
 * trên MinIO (reuse bucket 008, prefix `sticker/`). Soft FK với
 * `sticker_packs` qua cột pack_id; ràng buộc DB qua ON DELETE CASCADE.
 *
 * <p>Tin nhắn tham chiếu qua `messages.sticker_id` KHÔNG có FK cứng — admin
 * hard-delete sticker → tin cũ fallback "Sticker không khả dụng".
 *
 * <p>Feature 039 — Cùng bảng chứa sticker cá nhân: {@code packId} null,
 * {@code ownerUserId} khác null (CHECK ở DB: đúng một trong hai). Giữ chung bảng để
 * mọi lối đọc tin sticker (hàng tin, bookmark, realtime, chuyển tiếp) chạy y nguyên.
 * {@code url}/{@code mime}/{@code width}/{@code height} chép từ ảnh lúc tạo, nên
 * sticker đã ẩn vẫn render được trong tin cũ.
 */
@Entity
@Table(name = "stickers")
public class StickerEntity {

    @Id
    private String id;

    @Column(name = "pack_id", length = 64)
    private String packId;

    @Column(name = "sort_order", nullable = false)
    private int sortOrder;

    @Column(nullable = false, length = 500)
    private String url;

    @Column(nullable = false, length = 64)
    private String mime;

    @Column(nullable = false)
    private int width;

    @Column(nullable = false)
    private int height;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "owner_user_id", length = 40)
    private String ownerUserId;

    @Column(name = "image_hash", length = 64)
    private String imageHash;

    @Column(name = "collected_at")
    private Instant collectedAt;

    @Column(name = "hidden_at")
    private Instant hiddenAt;

    @Column(name = "first_sent_at")
    private Instant firstSentAt;

    protected StickerEntity() {}

    public StickerEntity(String id, String packId, int sortOrder, String url,
                         String mime, int width, int height, Instant createdAt) {
        this.id = id;
        this.packId = packId;
        this.sortOrder = sortOrder;
        this.url = url;
        this.mime = mime;
        this.width = width;
        this.height = height;
        this.createdAt = createdAt;
    }

    /** Feature 039 — Sticker cá nhân mới của {@code ownerUserId}, dùng ảnh {@code imageHash}. */
    public static StickerEntity personal(String id, String ownerUserId, String imageHash,
                                         StickerImageSnapshot image, Instant now) {
        var sticker = new StickerEntity(id, null, 0, image.url(), image.mime(),
                image.width(), image.height(), now);
        sticker.ownerUserId = ownerUserId;
        sticker.imageHash = imageHash;
        sticker.collectedAt = now;
        return sticker;
    }

    /** Hiển thị của ảnh mà sticker cá nhân chép lại lúc tạo. */
    public record StickerImageSnapshot(String url, String mime, int width, int height) {}

    /** Đưa sticker đã ẩn trở lại đầu bộ sưu tập (FR-028). */
    public void restoreToCollection(Instant now) {
        this.hiddenAt = null;
        this.collectedAt = now;
    }

    public boolean isPersonal() { return ownerUserId != null; }
    public boolean isHidden() { return hiddenAt != null; }

    public String getId() { return id; }
    public String getPackId() { return packId; }
    public int getSortOrder() { return sortOrder; }
    public String getUrl() { return url; }
    public String getMime() { return mime; }
    public int getWidth() { return width; }
    public int getHeight() { return height; }
    public Instant getCreatedAt() { return createdAt; }
    public String getOwnerUserId() { return ownerUserId; }
    public String getImageHash() { return imageHash; }
    public Instant getCollectedAt() { return collectedAt; }
    public Instant getHiddenAt() { return hiddenAt; }
    public Instant getFirstSentAt() { return firstSentAt; }
}
