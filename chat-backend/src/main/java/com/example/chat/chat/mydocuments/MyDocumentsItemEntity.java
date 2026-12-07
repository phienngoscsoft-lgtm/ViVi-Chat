package com.example.chat.chat.mydocuments;

import jakarta.persistence.AttributeConverter;
import jakarta.persistence.Column;
import jakarta.persistence.Convert;
import jakarta.persistence.Converter;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

/**
 * Feature 031 — Một nội dung chiếm dung lượng trong kho cá nhân.
 *
 * <p><b>Vì sao diện lưu trữ ở đây mà không ở {@code attachments}</b> — câu hỏi
 * đầu tiên người đọc sau sẽ đặt ra, vì đợt 1 từng đặt nó ở đó: lưu vào kho là
 * sao chép tin nhắn nhưng KHÔNG nhân bản file (030 INV-06), nên một dòng
 * {@code attachments} có thể vừa thuộc kho vừa thuộc một tin trong hội thoại
 * khác. Đánh nhãn "hết hạn sau 30 ngày" lên file dùng chung sẽ xoá mất nội dung
 * ngoài kho. Diện lưu trữ là quan hệ <i>người dùng ↔ mục trong kho</i>, nên nó
 * thuộc về bảng này.
 *
 * <p>Hệ quả: nhiều dòng có thể trỏ cùng một {@code attachmentId} — cùng file
 * lưu hai lần thì kho chỉ tốn dung lượng một lần, nên mọi phép tính dung lượng
 * phải distinct theo {@code attachmentId}.
 */
@Entity
@Table(name = "my_document_items")
public class MyDocumentsItemEntity {

    public enum StorageClass { PERMANENT, TEMPORARY }

    /** Nhóm hiển thị trong phân rã dung lượng, suy từ {@code content_type} của tin. */
    public enum Kind {
        IMAGE, VIDEO, FILE, AUDIO;

        public String wireValue() {
            return name().toLowerCase();
        }

        /** Trả null với loại nội dung không chiếm dung lượng (text, sticker, vị trí…). */
        public static Kind fromContentType(String contentType) {
            if (contentType == null) {
                return null;
            }
            return switch (contentType) {
                case "image" -> IMAGE;
                case "video" -> VIDEO;
                case "file" -> FILE;
                case "audio" -> AUDIO;
                default -> null;
            };
        }
    }

    @Converter
    public static class KindConverter implements AttributeConverter<Kind, String> {
        @Override
        public String convertToDatabaseColumn(Kind kind) {
            return kind == null ? null : kind.wireValue();
        }

        @Override
        public Kind convertToEntityAttribute(String value) {
            return value == null ? null : Kind.valueOf(value.toUpperCase());
        }
    }

    @Id
    @Column(name = "message_id", length = 40)
    private String messageId;

    @Column(name = "owner_id", nullable = false, length = 40)
    private String ownerId;

    @Column(name = "conversation_id", nullable = false, length = 40)
    private String conversationId;

    @Column(name = "attachment_id", nullable = false, length = 40)
    private String attachmentId;

    @Column(name = "size_bytes", nullable = false)
    private long sizeBytes;

    // Lưu chữ thường để khớp `content_type` của tin nhắn và giá trị trên API —
    // cột này cũng chính là thứ câu backfill của V52 đổ thẳng từ content_type.
    @Convert(converter = KindConverter.class)
    @Column(nullable = false, length = 16)
    private Kind kind;

    @Enumerated(EnumType.STRING)
    @Column(name = "storage_class", nullable = false, length = 16)
    private StorageClass storageClass;

    @Column(name = "expires_at")
    private Instant expiresAt;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    protected MyDocumentsItemEntity() {}

    public MyDocumentsItemEntity(String messageId, String ownerId, String conversationId,
                                 String attachmentId, long sizeBytes, Kind kind,
                                 StorageClass storageClass, Instant expiresAt, Instant createdAt) {
        this.messageId = messageId;
        this.ownerId = ownerId;
        this.conversationId = conversationId;
        this.attachmentId = attachmentId;
        this.sizeBytes = sizeBytes;
        this.kind = kind;
        this.storageClass = storageClass;
        this.expiresAt = expiresAt;
        this.createdAt = createdAt;
    }

    /**
     * Chuyển sang diện dài hạn. Bỏ mốc hết hạn cùng lúc — DB có CHECK buộc hai
     * thứ đi đôi, nên tách hai lệnh set sẽ ném ràng buộc.
     */
    public void keepPermanently() {
        this.storageClass = StorageClass.PERMANENT;
        this.expiresAt = null;
    }

    public boolean isTemporary() {
        return storageClass == StorageClass.TEMPORARY;
    }

    public String getMessageId() { return messageId; }
    public String getOwnerId() { return ownerId; }
    public String getConversationId() { return conversationId; }
    public String getAttachmentId() { return attachmentId; }
    public long getSizeBytes() { return sizeBytes; }
    public Kind getKind() { return kind; }
    public StorageClass getStorageClass() { return storageClass; }
    public Instant getExpiresAt() { return expiresAt; }
    public Instant getCreatedAt() { return createdAt; }
}
