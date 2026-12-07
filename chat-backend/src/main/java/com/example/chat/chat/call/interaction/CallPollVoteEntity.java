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
 * Feature 022 — một phiếu: user chọn option. PK (option_id, user_id) → mỗi user
 * tối đa 1 dòng / option. {@code pollId} lưu kèm để kiểm "đã bỏ phiếu poll này
 * chưa" (khoá sau submit) không cần join qua options.
 */
@Entity
@Table(name = "call_poll_votes")
@IdClass(CallPollVoteEntity.Key.class)
public class CallPollVoteEntity {

    @Id
    @Column(name = "option_id", nullable = false, length = 64)
    private String optionId;

    @Id
    @Column(name = "user_id", nullable = false, length = 64)
    private String userId;

    @Column(name = "poll_id", nullable = false, length = 64)
    private String pollId;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    public CallPollVoteEntity() {}

    public CallPollVoteEntity(String optionId, String userId, String pollId, Instant createdAt) {
        this.optionId = optionId;
        this.userId = userId;
        this.pollId = pollId;
        this.createdAt = createdAt;
    }

    public String getOptionId() { return optionId; }
    public void setOptionId(String optionId) { this.optionId = optionId; }

    public String getUserId() { return userId; }
    public void setUserId(String userId) { this.userId = userId; }

    public String getPollId() { return pollId; }
    public void setPollId(String pollId) { this.pollId = pollId; }

    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }

    public static class Key implements Serializable {
        private String optionId;
        private String userId;

        public Key() {}

        public Key(String optionId, String userId) {
            this.optionId = optionId;
            this.userId = userId;
        }

        public String getOptionId() { return optionId; }
        public void setOptionId(String optionId) { this.optionId = optionId; }

        public String getUserId() { return userId; }
        public void setUserId(String userId) { this.userId = userId; }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (o == null || getClass() != o.getClass()) return false;
            Key key = (Key) o;
            return Objects.equals(optionId, key.optionId) &&
                    Objects.equals(userId, key.userId);
        }

        @Override
        public int hashCode() {
            return Objects.hash(optionId, userId);
        }
    }
}
