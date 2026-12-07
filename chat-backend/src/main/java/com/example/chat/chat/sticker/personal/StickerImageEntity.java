package com.example.chat.chat.sticker.personal;

import com.example.chat.chat.sticker.StickerEntity;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

/**
 * Feature 039 — Ảnh sticker cá nhân đã xử lý, khoá theo SHA-256 nội dung.
 *
 * <p>Nhiều sticker (của một hay nhiều người) dùng chung một dòng: "Lưu thành sticker"
 * từ tin của người khác, hay hai người tải lên cùng một ảnh, không sinh thêm file
 * (FR-037). Không có bộ đếm tham chiếu — "còn ai dùng" tra thẳng
 * {@code stickers.image_hash}.
 */
@Entity
@Table(name = "sticker_images")
public class StickerImageEntity {

    @Id
    @Column(name = "hash", length = 64)
    private String hash;

    @Column(name = "object_key", nullable = false, length = 200)
    private String objectKey;

    @Column(nullable = false, length = 500)
    private String url;

    @Column(nullable = false, length = 32)
    private String mime;

    @Column(nullable = false)
    private int width;

    @Column(nullable = false)
    private int height;

    @Column(name = "size_bytes", nullable = false)
    private int sizeBytes;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    protected StickerImageEntity() {}

    public StickerImageEntity(String hash, String objectKey, String url, String mime,
                              int width, int height, int sizeBytes, Instant createdAt) {
        this.hash = hash;
        this.objectKey = objectKey;
        this.url = url;
        this.mime = mime;
        this.width = width;
        this.height = height;
        this.sizeBytes = sizeBytes;
        this.createdAt = createdAt;
    }

    /** Phần hiển thị mà sticker chép lại để render được cả khi đã ẩn. */
    public StickerEntity.StickerImageSnapshot snapshot() {
        return new StickerEntity.StickerImageSnapshot(url, mime, width, height);
    }

    public String getHash() { return hash; }
    public String getObjectKey() { return objectKey; }
    public String getUrl() { return url; }
    public String getMime() { return mime; }
    public int getWidth() { return width; }
    public int getHeight() { return height; }
    public int getSizeBytes() { return sizeBytes; }
    public Instant getCreatedAt() { return createdAt; }
}
