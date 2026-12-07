package com.example.chat.chat.room.joinrequest;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Entity;
import jakarta.persistence.Table;

import java.io.Serializable;
import java.time.Instant;
import java.util.Objects;

/**
 * Feature 037 — Một yêu cầu tham gia nhóm ĐANG CHỜ duyệt.
 *
 * <p>Không có cột trạng thái: xử lý xong (duyệt, từ chối, huỷ) là xoá hàng
 * (research.md QĐ-1). Khoá chính theo cặp (nhóm, người được đề xuất) nên mỗi
 * người tối đa một yêu cầu trong một nhóm (FR-016).
 */
@Entity
@Table(name = "room_join_requests")
public class RoomJoinRequestEntity {

    @EmbeddedId
    private Key id;

    /** Null khi tài khoản người đề xuất đã bị xoá hẳn — yêu cầu vẫn còn giá trị. */
    @Column(name = "requested_by", length = 40)
    private String requestedBy;

    @Column(name = "requested_at", nullable = false)
    private Instant requestedAt;

    protected RoomJoinRequestEntity() {}

    public String getConversationId() {
        return id.getConversationId();
    }

    public String getUserId() {
        return id.getUserId();
    }

    public String getRequestedBy() {
        return requestedBy;
    }

    public Instant getRequestedAt() {
        return requestedAt;
    }

    @Embeddable
    public static class Key implements Serializable {

        @Column(name = "conversation_id", nullable = false, length = 40)
        private String conversationId;

        @Column(name = "user_id", nullable = false, length = 40)
        private String userId;

        protected Key() {}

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
