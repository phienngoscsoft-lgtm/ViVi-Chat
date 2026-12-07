package com.example.chat.chat.call.interaction;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.IdClass;
import jakarta.persistence.Table;
import java.io.Serializable;
import java.time.Instant;
import java.util.Objects;

/**
 * Feature 022 — một lượt upvote của user cho một câu hỏi. PK (question_id,
 * user_id) → idempotent 1 upvote/người/câu; rút lại = xoá dòng.
 */
@Entity
@Table(name = "call_question_upvotes")
@IdClass(CallQuestionUpvoteEntity.Key.class)
public class CallQuestionUpvoteEntity {

    @Id
    @Column(name = "question_id", nullable = false, length = 64)
    private String questionId;

    @Id
    @Column(name = "user_id", nullable = false, length = 64)
    private String userId;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    public CallQuestionUpvoteEntity() {}

    public CallQuestionUpvoteEntity(String questionId, String userId, Instant createdAt) {
        this.questionId = questionId;
        this.userId = userId;
        this.createdAt = createdAt;
    }

    public String getQuestionId() { return questionId; }
    public void setQuestionId(String questionId) { this.questionId = questionId; }

    public String getUserId() { return userId; }
    public void setUserId(String userId) { this.userId = userId; }

    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }

    public static class Key implements Serializable {
        private String questionId;
        private String userId;

        public Key() {}

        public Key(String questionId, String userId) {
            this.questionId = questionId;
            this.userId = userId;
        }

        public String getQuestionId() { return questionId; }
        public void setQuestionId(String questionId) { this.questionId = questionId; }

        public String getUserId() { return userId; }
        public void setUserId(String userId) { this.userId = userId; }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (o == null || getClass() != o.getClass()) return false;
            Key key = (Key) o;
            return Objects.equals(questionId, key.questionId) &&
                    Objects.equals(userId, key.userId);
        }

        @Override
        public int hashCode() {
            return Objects.hash(questionId, userId);
        }
    }
}
