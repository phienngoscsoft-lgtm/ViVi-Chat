package com.example.chat.chat.poll;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

/**
 * Feature Bình chọn — một cuộc bình chọn trong hội thoại. Phương án lưu ở
 * {@link PollOptionEntity}, phiếu ở {@link PollVoteEntity}. Tin nhắn card tham
 * chiếu qua {@code messages.metadata.poll_id}.
 */
@Entity
@Table(name = "polls")
public class PollEntity {

    @Id
    @Column(length = 64)
    private String id;

    @Column(name = "conversation_id", nullable = false, length = 64)
    private String conversationId;

    @Column(name = "creator_id", nullable = false, length = 64)
    private String creatorId;

    @Column(nullable = false, length = 500)
    private String question;

    @Column(name = "allow_multiple", nullable = false)
    private boolean allowMultiple;

    @Column(nullable = false)
    private boolean closed;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    public PollEntity() {}

    public PollEntity(String id, String conversationId, String creatorId, String question,
                      boolean allowMultiple, boolean closed, Instant createdAt, Instant updatedAt) {
        this.id = id;
        this.conversationId = conversationId;
        this.creatorId = creatorId;
        this.question = question;
        this.allowMultiple = allowMultiple;
        this.closed = closed;
        this.createdAt = createdAt;
        this.updatedAt = updatedAt;
    }

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }

    public String getConversationId() { return conversationId; }
    public void setConversationId(String conversationId) { this.conversationId = conversationId; }

    public String getCreatorId() { return creatorId; }
    public void setCreatorId(String creatorId) { this.creatorId = creatorId; }

    public String getQuestion() { return question; }
    public void setQuestion(String question) { this.question = question; }

    public boolean isAllowMultiple() { return allowMultiple; }
    public void setAllowMultiple(boolean allowMultiple) { this.allowMultiple = allowMultiple; }

    public boolean isClosed() { return closed; }
    public void setClosed(boolean closed) { this.closed = closed; }

    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }

    public Instant getUpdatedAt() { return updatedAt; }
    public void setUpdatedAt(Instant updatedAt) { this.updatedAt = updatedAt; }
}
