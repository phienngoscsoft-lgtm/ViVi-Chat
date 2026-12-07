package com.example.chat.chat.conversation;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Entity;
import jakarta.persistence.Table;
import org.hibernate.annotations.DynamicUpdate;

import java.io.Serializable;
import java.time.Instant;
import java.util.Objects;

/**
 * {@code @DynamicUpdate}: dòng này bị nhiều luồng ghi từng cột riêng (mốc đọc, ghim,
 * tắt tiếng, thẻ, xoá lịch sử, vai trò). Mặc định Hibernate ghi lại MỌI cột, nên
 * {@code markAsRead} từng xoá mất ghim vừa commit (rà soát DB 2026-09-26, P2).
 */
@Entity
@Table(name = "conversation_members")
@DynamicUpdate
public class ConversationMemberEntity {

    // Feature 014 — Vai trò trong room. DM giữ "member" mặc định, không dùng.
    public static final String ROLE_ADMIN  = "admin";
    public static final String ROLE_MEMBER = "member";

    @EmbeddedId
    private Key id;

    @Column(nullable = false, length = 16)
    private String role;

    @org.hibernate.annotations.Generated(event = org.hibernate.generator.EventType.INSERT)
    @Column(name = "joined_at", nullable = false, insertable = false, updatable = false)
    private Instant joinedAt;

    @Column(name = "last_read_message_id", length = 40)
    private String lastReadMessageId;

    // DB-01 — Denormalize created_at của tin đã-đọc gần nhất. Cho phép unread
    // count so sánh trực tiếp trên khóa phân vùng (created_at) thay vì tra
    // messages theo id (không prune được partition). Luôn ghi cùng lúc với
    // lastReadMessageId.
    @Column(name = "last_read_at")
    private Instant lastReadAt;

    // Feature 013 — Pin per-user. NULL = không pin. Timestamp = thời điểm pin.
    @Column(name = "pinned_at")
    private Instant pinnedAt;

    // Feature 013 — Mute per-user. NULL = không mute. Timestamp tương lai =
    // giới hạn mute. Năm 9999-12-31 = mute vĩnh viễn.
    @Column(name = "muted_until")
    private Instant mutedUntil;

    // Feature 028 — thẻ phân loại per-user. Tham chiếu user_tags.id (không lưu
    // tên thẻ) để đổi tên/màu thẻ không làm mất phân loại đã gán.
    @Column(name = "assigned_tag_id", length = 40)
    private String assignedTagId;

    // Xóa lịch sử trò chuyện per-user (kiểu Zalo). NULL = chưa từng xóa. Timestamp =
    // thời điểm xóa gần nhất; chỉ hiện tin nhắn có created_at > mốc này cho user này.
    @Column(name = "history_cleared_at")
    private Instant historyClearedAt;

    // Trạng thái chuyển sang mục "Khác" per-user.
    @Column(name = "is_moved_to_khac", nullable = false)
    private boolean isMovedToKhac = false;

    protected ConversationMemberEntity() {}

    public ConversationMemberEntity(String conversationId, String userId, String role, Instant joinedAt) {
        this.id = new Key(conversationId, userId);
        this.role = role;
        this.joinedAt = joinedAt;
    }

    public Key getId() { return id; }
    public String getConversationId() { return id.getConversationId(); }
    public String getUserId() { return id.getUserId(); }
    public String getRole() { return role; }
    public Instant getJoinedAt() { return joinedAt; }
    public String getLastReadMessageId() { return lastReadMessageId; }

    public void setLastReadMessageId(String lastReadMessageId) {
        this.lastReadMessageId = lastReadMessageId;
    }

    public Instant getLastReadAt() { return lastReadAt; }
    public void setLastReadAt(Instant lastReadAt) { this.lastReadAt = lastReadAt; }

    public Instant getPinnedAt() { return pinnedAt; }
    public void setPinnedAt(Instant pinnedAt) { this.pinnedAt = pinnedAt; }

    public Instant getMutedUntil() { return mutedUntil; }
    public void setMutedUntil(Instant mutedUntil) { this.mutedUntil = mutedUntil; }

    public String getAssignedTagId() { return assignedTagId; }
    public void setAssignedTagId(String assignedTagId) { this.assignedTagId = assignedTagId; }

    public Instant getHistoryClearedAt() { return historyClearedAt; }
    public void setHistoryClearedAt(Instant historyClearedAt) { this.historyClearedAt = historyClearedAt; }

    public boolean isMovedToKhac() { return isMovedToKhac; }
    public void setMovedToKhac(boolean movedToKhac) { isMovedToKhac = movedToKhac; }

    public boolean isPinned() { return pinnedAt != null; }

    /** True khi mute hiện đang hiệu lực (mutedUntil ở tương lai). */
    public boolean isMutedNow() {
        return mutedUntil != null && mutedUntil.isAfter(Instant.now());
    }

    /** Feature 014 — true nếu thành viên có vai trò admin trong room. */
    public boolean isAdmin() { return ROLE_ADMIN.equals(role); }

    public void setRole(String role) { this.role = role; }

    @Embeddable
    public static class Key implements Serializable {

        @Column(name = "conversation_id", length = 40)
        private String conversationId;

        @Column(name = "user_id", length = 40)
        private String userId;

        protected Key() {}

        public Key(String conversationId, String userId) {
            this.conversationId = conversationId;
            this.userId = userId;
        }

        public String getConversationId() { return conversationId; }
        public String getUserId() { return userId; }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (!(o instanceof Key k)) return false;
            return Objects.equals(conversationId, k.conversationId)
                    && Objects.equals(userId, k.userId);
        }

        @Override
        public int hashCode() {
            return Objects.hash(conversationId, userId);
        }
    }
}
