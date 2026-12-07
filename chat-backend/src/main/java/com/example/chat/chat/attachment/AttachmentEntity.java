package com.example.chat.chat.attachment;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

/**
 * Feature 016 — Hồ sơ vòng đời một file đính kèm trên storage.
 *
 * <p>Diện lưu trữ (dài hạn / lưu tạm) KHÔNG nằm ở đây: một file có thể vừa
 * thuộc kho cá nhân vừa thuộc một tin nhắn ngoài kho, nên nhãn đó là quan hệ
 * "người dùng ↔ mục trong kho" và sống ở {@code my_document_items} (feature 031).
 *
 * <p>Trạng thái: {@code PENDING} (đã upload, chưa gắn vào tin nhắn) →
 * {@code ATTACHED} (đã gắn, chỉ khi {@code verified=true}) → {@code DELETED}
 * (object đã xoá — verify fail, orphan GC, hoặc purge tin nhắn cuối cùng).
 * Tham chiếu message → attachment nằm trong {@code messages.metadata->>'attachment_id'}.
 */
@Entity
@Table(name = "attachments")
public class AttachmentEntity {

    public enum Status { PENDING, ATTACHED, DELETED }

    @Id
    private String id;

    @Column(name = "uploader_id", nullable = false, length = 40)
    private String uploaderId;

    @Column(name = "object_key", nullable = false, length = 255)
    private String objectKey;

    @Column(nullable = false, length = 100)
    private String mime;

    @Column(name = "size_bytes", nullable = false)
    private long sizeBytes;

    @Column(nullable = false, length = 100)
    private String name;

    private Integer width;

    private Integer height;

    @Column(name = "duration_ms")
    private Long durationMs;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private Status status;

    @Column(nullable = false)
    private boolean verified;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "attached_at")
    private Instant attachedAt;

    protected AttachmentEntity() {}

    public AttachmentEntity(String id, String uploaderId, String objectKey, String mime,
                            long sizeBytes, String name, Integer width, Integer height,
                            Long durationMs, boolean verified, Instant createdAt) {
        this.id = id;
        this.uploaderId = uploaderId;
        this.objectKey = objectKey;
        this.mime = mime;
        this.sizeBytes = sizeBytes;
        this.name = name;
        this.width = width;
        this.height = height;
        this.durationMs = durationMs;
        this.status = Status.PENDING;
        this.verified = verified;
        this.createdAt = createdAt;
    }

    public String getId() { return id; }
    public String getUploaderId() { return uploaderId; }
    public String getObjectKey() { return objectKey; }
    public String getMime() { return mime; }
    public void setMime(String mime) { this.mime = mime; }
    public long getSizeBytes() { return sizeBytes; }
    public void setSizeBytes(long sizeBytes) { this.sizeBytes = sizeBytes; }
    public String getName() { return name; }
    public Integer getWidth() { return width; }
    public Integer getHeight() { return height; }
    public Long getDurationMs() { return durationMs; }
    public Status getStatus() { return status; }
    public void setStatus(Status status) { this.status = status; }
    public boolean isVerified() { return verified; }
    public void setVerified(boolean verified) { this.verified = verified; }
    public Instant getCreatedAt() { return createdAt; }
    public Instant getAttachedAt() { return attachedAt; }
    public void setAttachedAt(Instant attachedAt) { this.attachedAt = attachedAt; }
}
