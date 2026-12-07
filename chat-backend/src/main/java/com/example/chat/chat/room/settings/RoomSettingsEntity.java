package com.example.chat.chat.room.settings;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

/**
 * Feature 029 — Các cờ quyền & hiển thị của một nhóm, quan hệ 1-1 với
 * {@code conversations} qua khoá chính chung. DM không có hàng và không bao giờ
 * cần (FR-004).
 *
 * <p>Giá trị mặc định ở đây phải khớp với DEFAULT trong V55 và với
 * {@code RoomSettings.defaults} phía frontend — ba chỗ cùng mô tả một bộ mặc
 * định, lệch nhau là giao diện nhấp nháy giữa hai trạng thái.
 *
 * <p>Feature 037 thêm cờ thứ 8 {@code requireMemberApproval} (DEFAULT trong V69).
 */
@Entity
@Table(name = "room_settings")
public class RoomSettingsEntity {

    @Id
    @Column(name = "conversation_id", length = 40)
    private String conversationId;

    @Column(name = "allow_member_edit_profile", nullable = false)
    private boolean allowMemberEditProfile = false;

    @Column(name = "allow_member_pin", nullable = false)
    private boolean allowMemberPin = true;

    @Column(name = "allow_member_create_note", nullable = false)
    private boolean allowMemberCreateNote = true;

    @Column(name = "allow_member_create_poll", nullable = false)
    private boolean allowMemberCreatePoll = true;

    @Column(name = "allow_member_send_message", nullable = false)
    private boolean allowMemberSendMessage = true;

    @Column(name = "highlight_admin_messages", nullable = false)
    private boolean highlightAdminMessages = true;

    @Column(name = "allow_new_member_read_history", nullable = false)
    private boolean allowNewMemberReadHistory = true;

    /**
     * Feature 037 — Mặc định BẬT: mở quyền thêm thành viên cho thành viên thường
     * mà không để ai vào nhóm khi trưởng/phó nhóm chưa đồng ý (FR-002).
     */
    @Column(name = "require_member_approval", nullable = false)
    private boolean requireMemberApproval = true;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt = Instant.now();

    @Column(name = "updated_by", length = 40)
    private String updatedBy;

    protected RoomSettingsEntity() {}

    /** Hàng mới với toàn bộ mặc định — dùng khi tạo nhóm. */
    public RoomSettingsEntity(String conversationId) {
        this.conversationId = conversationId;
        this.updatedAt = Instant.now();
    }

    public String getConversationId() { return conversationId; }

    public boolean isAllowMemberEditProfile() { return allowMemberEditProfile; }
    public void setAllowMemberEditProfile(boolean v) { this.allowMemberEditProfile = v; }

    public boolean isAllowMemberPin() { return allowMemberPin; }
    public void setAllowMemberPin(boolean v) { this.allowMemberPin = v; }

    public boolean isAllowMemberCreateNote() { return allowMemberCreateNote; }
    public void setAllowMemberCreateNote(boolean v) { this.allowMemberCreateNote = v; }

    public boolean isAllowMemberCreatePoll() { return allowMemberCreatePoll; }
    public void setAllowMemberCreatePoll(boolean v) { this.allowMemberCreatePoll = v; }

    public boolean isAllowMemberSendMessage() { return allowMemberSendMessage; }
    public void setAllowMemberSendMessage(boolean v) { this.allowMemberSendMessage = v; }

    public boolean isHighlightAdminMessages() { return highlightAdminMessages; }
    public void setHighlightAdminMessages(boolean v) { this.highlightAdminMessages = v; }

    public boolean isAllowNewMemberReadHistory() { return allowNewMemberReadHistory; }
    public void setAllowNewMemberReadHistory(boolean v) { this.allowNewMemberReadHistory = v; }

    public boolean isRequireMemberApproval() { return requireMemberApproval; }
    public void setRequireMemberApproval(boolean v) { this.requireMemberApproval = v; }

    public Instant getUpdatedAt() { return updatedAt; }
    public void setUpdatedAt(Instant updatedAt) { this.updatedAt = updatedAt; }

    public String getUpdatedBy() { return updatedBy; }
    public void setUpdatedBy(String updatedBy) { this.updatedBy = updatedBy; }
}
