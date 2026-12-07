package com.example.chat.chat.reaction;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Entity;
import jakarta.persistence.Table;

import java.io.Serializable;
import java.time.Instant;
import java.util.Objects;

@Entity
@Table(name = "message_reactions")
public class MessageReactionEntity {

    @EmbeddedId
    private Key id;

    @Column(nullable = false, length = 16)
    private String emoji;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    protected MessageReactionEntity() {}

    public MessageReactionEntity(String messageId, String userId, String emoji, Instant createdAt) {
        this.id = new Key(messageId, userId);
        this.emoji = emoji;
        this.createdAt = createdAt;
    }

    public Key getId() { return id; }
    public String getMessageId() { return id.getMessageId(); }
    public String getUserId() { return id.getUserId(); }
    public String getEmoji() { return emoji; }
    public Instant getCreatedAt() { return createdAt; }

    public void setEmoji(String emoji) { this.emoji = emoji; }

    @Embeddable
    public static class Key implements Serializable {

        @Column(name = "message_id", length = 40)
        private String messageId;

        @Column(name = "user_id", length = 40)
        private String userId;

        protected Key() {}

        public Key(String messageId, String userId) {
            this.messageId = messageId;
            this.userId = userId;
        }

        public String getMessageId() { return messageId; }
        public String getUserId() { return userId; }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (!(o instanceof Key k)) return false;
            return Objects.equals(messageId, k.messageId) && Objects.equals(userId, k.userId);
        }

        @Override
        public int hashCode() {
            return Objects.hash(messageId, userId);
        }
    }
}
