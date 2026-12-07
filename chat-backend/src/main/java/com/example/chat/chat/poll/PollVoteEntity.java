package com.example.chat.chat.poll;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.IdClass;
import jakarta.persistence.Table;
import java.io.Serializable;
import java.time.Instant;
import java.util.Objects;

/**
 * Feature Bình chọn — một phiếu: user chọn option. PK (option_id, user_id) →
 * mỗi user tối đa 1 phiếu / option. {@code pollId} lưu kèm để truy vấn/xoá theo
 * poll (khi đổi phiếu) không cần join qua poll_options.
 */
@Entity
@Table(name = "poll_votes")
@IdClass(PollVoteEntity.Key.class)
public class PollVoteEntity {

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

    public PollVoteEntity() {}

    public PollVoteEntity(String optionId, String userId, String pollId, Instant createdAt) {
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
