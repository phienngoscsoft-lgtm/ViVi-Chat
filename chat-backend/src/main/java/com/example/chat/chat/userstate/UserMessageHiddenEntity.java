package com.example.chat.chat.userstate;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Entity;
import jakarta.persistence.Table;

import java.io.Serializable;
import java.time.Instant;
import java.util.Objects;

/**
 * Đánh dấu một tin đã bị ẩn ở phía user nào. Cá nhân, peer không thấy.
 * Cascade xoá khi user / message bị xoá cứng (xem V8 migration).
 */
@Entity
@Table(name = "user_message_hidden")
public class UserMessageHiddenEntity {

    @EmbeddedId
    private Key id;

    @Column(name = "hidden_at", nullable = false)
    private Instant hiddenAt;

    protected UserMessageHiddenEntity() {}

    public UserMessageHiddenEntity(String userId, String messageId, Instant hiddenAt) {
        this.id = new Key(userId, messageId);
        this.hiddenAt = hiddenAt;
    }

    public Key getId() { return id; }
    public String getUserId() { return id.getUserId(); }
    public String getMessageId() { return id.getMessageId(); }
    public Instant getHiddenAt() { return hiddenAt; }

    @Embeddable
    public static class Key implements Serializable {
        @Column(name = "user_id", length = 40)
        private String userId;

        @Column(name = "message_id", length = 40)
        private String messageId;

        protected Key() {}

        public Key(String userId, String messageId) {
            this.userId = userId;
            this.messageId = messageId;
        }

        public String getUserId() { return userId; }
        public String getMessageId() { return messageId; }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (!(o instanceof Key k)) return false;
            return Objects.equals(userId, k.userId) && Objects.equals(messageId, k.messageId);
        }

        @Override
        public int hashCode() {
            return Objects.hash(userId, messageId);
        }
    }
}
