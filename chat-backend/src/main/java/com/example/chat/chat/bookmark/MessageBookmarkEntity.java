package com.example.chat.chat.bookmark;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Entity;
import jakarta.persistence.Table;

import java.io.Serializable;
import java.time.Instant;
import java.util.Objects;

/**
 * Bookmark cá nhân của user trên một message ("Tin nhắn quan trọng" — Zalo).
 * Cá nhân — peer không thấy. Cascade xoá khi user delete-for-me cùng tin
 * (FR-034).
 */
@Entity
@Table(name = "message_bookmarks")
public class MessageBookmarkEntity {

    @EmbeddedId
    private Key id;

    @Column(name = "bookmarked_at", nullable = false)
    private Instant bookmarkedAt;

    protected MessageBookmarkEntity() {}

    public MessageBookmarkEntity(String userId, String messageId, Instant bookmarkedAt) {
        this.id = new Key(userId, messageId);
        this.bookmarkedAt = bookmarkedAt;
    }

    public Key getId() { return id; }
    public String getUserId() { return id.getUserId(); }
    public String getMessageId() { return id.getMessageId(); }
    public Instant getBookmarkedAt() { return bookmarkedAt; }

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
