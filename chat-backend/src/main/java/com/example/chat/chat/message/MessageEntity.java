package com.example.chat.chat.message;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.type.SqlTypes;

import java.time.Instant;

@Entity
@Table(name = "messages")
public class MessageEntity {

    @Id
    private String id;

    @Column(name = "conversation_id", nullable = false, length = 40)
    private String conversationId;

    @Column(name = "sender_id", nullable = false, length = 40)
    private String senderId;

    @Column(name = "client_message_id", length = 64)
    private String clientMessageId;

    @Column(name = "content_type", nullable = false, length = 16)
    private String contentType;

    @Column(columnDefinition = "text")
    private String text;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(name = "metadata", columnDefinition = "jsonb")
    private MessageMetadata metadata;

    private MessageMetadata ensureMetadata() {
        if (this.metadata == null) {
            this.metadata = new MessageMetadata();
        }
        return this.metadata;
    }

    @org.hibernate.annotations.Generated(event = org.hibernate.generator.EventType.INSERT)
    @Column(name = "created_at", nullable = false, insertable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "edited_at")
    private Instant editedAt;

    @Column(name = "deleted_at")
    private Instant deletedAt;

    // Feature 003 — Recall metadata
    @Column(name = "recalled_at")
    private Instant recalledAt;

    // Feature 003 — Reply ref (denormalized snapshot tại thời điểm gửi)
    @Column(name = "reply_to_message_id", length = 40)
    private String replyToMessageId;

    @Column(name = "reply_to_snippet", length = 80)
    private String replyToSnippet;

    @Column(name = "reply_to_sender_name", length = 128)
    private String replyToSenderName;

    // Khoá để tìm ngược mọi trích dẫn của một người khi họ đổi tên hiển thị —
    // `reply_to_sender_name` được cập nhật hàng loạt theo cột này.
    @Column(name = "reply_to_sender_id", length = 40)
    private String replyToSenderId;

    @Column(name = "reply_to_is_recalled", nullable = false)
    private boolean replyToIsRecalled;

    // Feature 003 — Forward metadata
    @Column(name = "forwarded_from_message_id", length = 40)
    private String forwardedFromMessageId;

    @Column(name = "forward_batch_id", length = 40)
    private String forwardBatchId;

    // Feature 013 — Link aggregation. Set tại write-time (DmService.sendDm)
    // bằng UrlExtractor. firstUrl = match đầu tiên của regex https?://...
    @Column(name = "has_url", nullable = false)
    private boolean hasUrl;

    @Column(name = "first_url", columnDefinition = "text")
    private String firstUrl;



    protected MessageEntity() {}

    public MessageEntity(String id, String conversationId, String senderId, String clientMessageId,
                         String contentType, String text, Instant createdAt) {
        this.id = id;
        this.conversationId = conversationId;
        this.senderId = senderId;
        this.clientMessageId = clientMessageId;
        this.contentType = contentType;
        this.text = text;
        this.createdAt = createdAt;
    }

    public String getId() { return id; }
    public String getConversationId() { return conversationId; }
    public String getSenderId() { return senderId; }
    public String getClientMessageId() { return clientMessageId; }
    public String getContentType() { return contentType; }
    public String getText() { return text; }
    public void setText(String text) { this.text = text; }
    public String getAttachmentUrl() { return metadata != null ? metadata.getAttachmentUrl() : null; }
    public void setAttachmentUrl(String attachmentUrl) { ensureMetadata().setAttachmentUrl(attachmentUrl); }
    public String getAttachmentMime() { return metadata != null ? metadata.getAttachmentMime() : null; }
    public void setAttachmentMime(String v) { ensureMetadata().setAttachmentMime(v); }
    public Long getAttachmentSize() { return metadata != null ? metadata.getAttachmentSize() : null; }
    public void setAttachmentSize(Long v) { ensureMetadata().setAttachmentSize(v); }
    public String getAttachmentName() { return metadata != null ? metadata.getAttachmentName() : null; }
    public void setAttachmentName(String v) { ensureMetadata().setAttachmentName(v); }
    public Integer getAttachmentWidth() { return metadata != null ? metadata.getAttachmentWidth() : null; }
    public void setAttachmentWidth(Integer v) { ensureMetadata().setAttachmentWidth(v); }
    public Integer getAttachmentHeight() { return metadata != null ? metadata.getAttachmentHeight() : null; }
    public void setAttachmentHeight(Integer v) { ensureMetadata().setAttachmentHeight(v); }
    public Long getAttachmentDurationMs() { return metadata != null ? metadata.getAttachmentDurationMs() : null; }
    public void setAttachmentDurationMs(Long v) { ensureMetadata().setAttachmentDurationMs(v); }

    // Feature 016 — tham chiếu bảng attachments + object key để ký link tải.
    public String getAttachmentId() { return metadata != null ? metadata.getAttachmentId() : null; }
    public void setAttachmentId(String v) { ensureMetadata().setAttachmentId(v); }
    public String getAttachmentObjectKey() { return metadata != null ? metadata.getAttachmentObjectKey() : null; }
    public void setAttachmentObjectKey(String v) { ensureMetadata().setAttachmentObjectKey(v); }

    public String getStickerId() { return metadata != null ? metadata.getStickerId() : null; }
    public void setStickerId(String stickerId) { ensureMetadata().setStickerId(stickerId); }

    public String getContactUserId() { return metadata != null ? metadata.getContactUserId() : null; }
    public void setContactUserId(String v) { ensureMetadata().setContactUserId(v); }
    public String getContactUsername() { return metadata != null ? metadata.getContactUsername() : null; }
    public void setContactUsername(String v) { ensureMetadata().setContactUsername(v); }
    public String getContactDisplayName() { return metadata != null ? metadata.getContactDisplayName() : null; }
    public void setContactDisplayName(String v) { ensureMetadata().setContactDisplayName(v); }
    public String getContactAvatarUrl() { return metadata != null ? metadata.getContactAvatarUrl() : null; }
    public void setContactAvatarUrl(String v) { ensureMetadata().setContactAvatarUrl(v); }

    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }
    public Instant getEditedAt() { return editedAt; }
    public void setEditedAt(Instant editedAt) { this.editedAt = editedAt; }
    public Instant getDeletedAt() { return deletedAt; }
    public void setDeletedAt(Instant deletedAt) { this.deletedAt = deletedAt; }

    public Instant getRecalledAt() { return recalledAt; }
    public void setRecalledAt(Instant recalledAt) { this.recalledAt = recalledAt; }

    public String getReplyToMessageId() { return replyToMessageId; }
    public void setReplyToMessageId(String v) { this.replyToMessageId = v; }
    public String getReplyToSnippet() { return replyToSnippet; }
    public void setReplyToSnippet(String v) { this.replyToSnippet = v; }
    public String getReplyToSenderName() { return replyToSenderName; }
    public void setReplyToSenderName(String v) { this.replyToSenderName = v; }
    public String getReplyToSenderId() { return replyToSenderId; }
    public void setReplyToSenderId(String v) { this.replyToSenderId = v; }
    public boolean isReplyToIsRecalled() { return replyToIsRecalled; }
    public void setReplyToIsRecalled(boolean v) { this.replyToIsRecalled = v; }

    public String getForwardedFromMessageId() { return forwardedFromMessageId; }
    public void setForwardedFromMessageId(String v) { this.forwardedFromMessageId = v; }
    public String getForwardBatchId() { return forwardBatchId; }
    public void setForwardBatchId(String v) { this.forwardBatchId = v; }

    public boolean isRecalled() { return recalledAt != null; }
    public boolean isForwarded() { return forwardedFromMessageId != null; }

    public boolean isHasUrl() { return hasUrl; }
    public void setHasUrl(boolean hasUrl) { this.hasUrl = hasUrl; }
    public String getFirstUrl() { return firstUrl; }
    public void setFirstUrl(String firstUrl) { this.firstUrl = firstUrl; }

    public String getLinkTitle() { return metadata != null ? metadata.getLinkTitle() : null; }
    public void setLinkTitle(String v) { ensureMetadata().setLinkTitle(v); }
    public String getLinkDescription() { return metadata != null ? metadata.getLinkDescription() : null; }
    public void setLinkDescription(String v) { ensureMetadata().setLinkDescription(v); }
    public String getLinkImageUrl() { return metadata != null ? metadata.getLinkImageUrl() : null; }
    public void setLinkImageUrl(String v) { ensureMetadata().setLinkImageUrl(v); }
    public String getLinkSiteName() { return metadata != null ? metadata.getLinkSiteName() : null; }
    public void setLinkSiteName(String v) { ensureMetadata().setLinkSiteName(v); }

    public String getAppointmentId() { return metadata != null ? metadata.getAppointmentId() : null; }
    public void setAppointmentId(String appointmentId) { ensureMetadata().setAppointmentId(appointmentId); }

    public Double getLocationLat() { return metadata != null ? metadata.getLocationLat() : null; }
    public void setLocationLat(Double v) { ensureMetadata().setLocationLat(v); }
    public Double getLocationLng() { return metadata != null ? metadata.getLocationLng() : null; }
    public void setLocationLng(Double v) { ensureMetadata().setLocationLng(v); }
    public String getLocationLabel() { return metadata != null ? metadata.getLocationLabel() : null; }
    public void setLocationLabel(String v) { ensureMetadata().setLocationLabel(v); }
    public String getLocationAddress() { return metadata != null ? metadata.getLocationAddress() : null; }
    public void setLocationAddress(String v) { ensureMetadata().setLocationAddress(v); }

    public String getPollId() { return metadata != null ? metadata.getPollId() : null; }
    public void setPollId(String v) { ensureMetadata().setPollId(v); }

    // Feature 017 (call) — snapshot lịch sử cuộc gọi, set một lần khi cuộc gọi kết thúc.
    public String getCallId() { return metadata != null ? metadata.getCallId() : null; }
    public void setCallId(String v) { ensureMetadata().setCallId(v); }
    public void setCallMediaType(String v) { ensureMetadata().setCallMediaType(v); }
    public void setCallOutcome(String v) { ensureMetadata().setCallOutcome(v); }
    public void setCallDurationSeconds(Integer v) { ensureMetadata().setCallDurationSeconds(v); }
    public void setCallInitiatorId(String v) { ensureMetadata().setCallInitiatorId(v); }

    public java.util.List<String> getMentionedUserIds() { return metadata != null ? metadata.getMentionedUserIds() : null; }
    public void setMentionedUserIds(java.util.List<String> v) { ensureMetadata().setMentionedUserIds(v); }
    public boolean isMentionsAll() { return metadata != null && Boolean.TRUE.equals(metadata.getMentionsAll()); }
    public void setMentionsAll(boolean v) { ensureMetadata().setMentionsAll(v ? Boolean.TRUE : null); }

    // Feature 040 — định dạng chữ.
    public com.example.chat.chat.message.format.MessageTextFormat getTextFormat() {
        return metadata != null ? metadata.getTextFormat() : null;
    }
    public void setTextFormat(com.example.chat.chat.message.format.MessageTextFormat v) {
        if (v == null && metadata == null) return;
        ensureMetadata().setTextFormat(v);
    }

    public MessageMetadata getMetadata() { return metadata; }
    public void setMetadata(MessageMetadata metadata) { this.metadata = metadata; }

    public boolean hasLinkPreview() {
        if (metadata == null) return false;
        return metadata.getLinkTitle() != null || metadata.getLinkDescription() != null
                || metadata.getLinkImageUrl() != null || metadata.getLinkSiteName() != null;
    }
}
