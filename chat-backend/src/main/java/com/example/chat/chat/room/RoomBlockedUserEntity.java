package com.example.chat.chat.room;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Entity;
import jakarta.persistence.Table;

import java.io.Serializable;
import java.time.Instant;
import java.util.Objects;

@Entity
@Table(name = "room_blocked_users")
public class RoomBlockedUserEntity {

    @EmbeddedId
    private Key id;

    @Column(name = "blocked_by", nullable = false, length = 40)
    private String blockedBy;

    @Column(name = "blocked_at", nullable = false)
    private Instant blockedAt;

    public RoomBlockedUserEntity() {}

    public RoomBlockedUserEntity(String conversationId, String userId, String blockedBy, Instant blockedAt) {
        this.id = new Key(conversationId, userId);
        this.blockedBy = blockedBy;
        this.blockedAt = blockedAt;
    }

    public Key getId() {
        return id;
    }

    public String getConversationId() {
        return id != null ? id.getConversationId() : null;
    }

    public String getUserId() {
        return id != null ? id.getUserId() : null;
    }

    public String getBlockedBy() {
        return blockedBy;
    }

    public Instant getBlockedAt() {
        return blockedAt;
    }

    @Embeddable
    public static class Key implements Serializable {

        @Column(name = "conversation_id", nullable = false, length = 40)
        private String conversationId;

        @Column(name = "user_id", nullable = false, length = 40)
        private String userId;

        public Key() {}

        public Key(String conversationId, String userId) {
            this.conversationId = conversationId;
            this.userId = userId;
        }

        public String getConversationId() {
            return conversationId;
        }

        public String getUserId() {
            return userId;
        }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (o == null || getClass() != o.getClass()) return false;
            Key key = (Key) o;
            return Objects.equals(conversationId, key.conversationId)
                    && Objects.equals(userId, key.userId);
        }

        @Override
        public int hashCode() {
            return Objects.hash(conversationId, userId);
        }
    }
}
