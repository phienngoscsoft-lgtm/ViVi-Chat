package com.example.chat.chat.call.interaction;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

/**
 * Feature 022 — một câu hỏi text trong cuộc gọi (Q&A). {@code upvoteCount} là
 * bản denormalize; nguồn sự thật là {@link CallQuestionUpvoteEntity}, cập nhật
 * trong cùng transaction để không lệch.
 */
@Entity
@Table(name = "call_questions")
public class CallQuestionEntity {

    @Id
    @Column(length = 64)
    private String id;

    @Column(name = "call_id", nullable = false, length = 64)
    private String callId;

    @Column(name = "asker_id", nullable = false, length = 64)
    private String askerId;

    @Column(nullable = false, length = 1000)
    private String text;

    @Column(nullable = false)
    private boolean answered;

    @Column(name = "answered_at")
    private Instant answeredAt;

    @Column(name = "upvote_count", nullable = false)
    private int upvoteCount;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    public CallQuestionEntity() {}

    public CallQuestionEntity(String id, String callId, String askerId, String text,
                              boolean answered, Instant answeredAt, int upvoteCount, Instant createdAt) {
        this.id = id;
        this.callId = callId;
        this.askerId = askerId;
        this.text = text;
        this.answered = answered;
        this.answeredAt = answeredAt;
        this.upvoteCount = upvoteCount;
        this.createdAt = createdAt;
    }

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }

    public String getCallId() { return callId; }
    public void setCallId(String callId) { this.callId = callId; }

    public String getAskerId() { return askerId; }
    public void setAskerId(String askerId) { this.askerId = askerId; }

    public String getText() { return text; }
    public void setText(String text) { this.text = text; }

    public boolean isAnswered() { return answered; }
    public void setAnswered(boolean answered) { this.answered = answered; }

    public Instant getAnsweredAt() { return answeredAt; }
    public void setAnsweredAt(Instant answeredAt) { this.answeredAt = answeredAt; }

    public int getUpvoteCount() { return upvoteCount; }
    public void setUpvoteCount(int upvoteCount) { this.upvoteCount = upvoteCount; }

    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }
}
