package com.example.chat.chat.note;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

/**
 * Feature 027 — một ghi chú của hội thoại.
 *
 * Là thực thể riêng chứ không phải tin nhắn: sửa nội dung ghi chú không đi qua
 * luật thu hồi / lịch sử chỉnh sửa của tin nhắn.
 */
@Entity
@Table(name = "notes")
public class NoteEntity {

    @Id
    @Column(name = "id", nullable = false, length = 64)
    private String id;

    @Column(name = "conversation_id", nullable = false, length = 64)
    private String conversationId;

    @Column(name = "creator_id", nullable = false, length = 64)
    private String creatorId;

    @Column(name = "content", nullable = false, length = 2000)
    private String content;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    /** Ghim lên đầu bảng tin hội thoại. Độc lập với ghim tin nhắn (feature 025). */
    @Column(name = "pinned", nullable = false)
    private boolean pinned;

    public NoteEntity() {}

    public NoteEntity(String id, String conversationId, String creatorId, String content,
                      Instant createdAt, Instant updatedAt, boolean pinned) {
        this.id = id;
        this.conversationId = conversationId;
        this.creatorId = creatorId;
        this.content = content;
        this.createdAt = createdAt;
        this.updatedAt = updatedAt;
        this.pinned = pinned;
    }

    public String getId() { return id; }
    public String getConversationId() { return conversationId; }
    public String getCreatorId() { return creatorId; }

    public String getContent() { return content; }
    public void setContent(String content) { this.content = content; }

    public Instant getCreatedAt() { return createdAt; }

    public Instant getUpdatedAt() { return updatedAt; }
    public void setUpdatedAt(Instant updatedAt) { this.updatedAt = updatedAt; }

    public boolean isPinned() { return pinned; }
    public void setPinned(boolean pinned) { this.pinned = pinned; }
}
