package com.example.chat.chat.message;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.databind.PropertyNamingStrategies;
import com.fasterxml.jackson.databind.annotation.JsonNaming;

import com.example.chat.chat.message.format.MessageTextFormat;

import java.io.Serializable;
import java.util.List;

@JsonIgnoreProperties(ignoreUnknown = true)
@JsonInclude(JsonInclude.Include.NON_NULL)
@JsonNaming(PropertyNamingStrategies.SnakeCaseStrategy.class)
public class MessageMetadata implements Serializable {
    private String attachmentUrl;
    private String attachmentMime;
    private Long attachmentSize;
    private String attachmentName;
    private Integer attachmentWidth;
    private Integer attachmentHeight;
    private Long attachmentDurationMs;

    // Feature 016 — tham chiếu bảng attachments + object key trên storage.
    // objectKey lưu kèm để ký presigned GET khi build payload mà không cần
    // query bảng attachments (tránh N+1 trên history).
    private String attachmentId;
    private String attachmentObjectKey;

    private String stickerId;

    private String contactUserId;
    private String contactUsername;
    private String contactDisplayName;
    private String contactAvatarUrl;

    private String linkTitle;
    private String linkDescription;
    private String linkImageUrl;
    private String linkSiteName;

    private String appointmentId;

    // Vị trí (location share) — snapshot toạ độ + nhãn/địa chỉ tại send-time.
    private Double locationLat;
    private Double locationLng;
    private String locationLabel;
    private String locationAddress;

    // Bình chọn (poll) — tham chiếu bảng polls. Trạng thái phiếu load runtime.
    private String pollId;

    // @mention — chỉ dùng cho tin nhóm. Lưu userId (bền khi đổi tên hiển thị).
    // mentionsAll = true khi người gửi nhắc cả nhóm (@All).
    private List<String> mentionedUserIds;
    private Boolean mentionsAll;

    // Feature 017 — Lịch sử cuộc gọi (content_type=call). Snapshot tại thời điểm
    // kết thúc — không JOIN bảng calls khi build payload (tránh N+1 trên history).
    private String callId;
    private String callMediaType;
    private String callOutcome;
    private Integer callDurationSeconds;
    private String callInitiatorId;

    // Feature 040 — định dạng chữ (kiểu chữ theo vị trí + dòng danh sách), đã qua
    // TextFormatSanitizer. Null với tin không định dạng. Thu hồi tin thì mất theo
    // withOnlyStorageReference() như mọi nội dung khác.
    private MessageTextFormat textFormat;

    public MessageMetadata() {}

    /**
     * Phần metadata còn lại sau khi tin bị thu hồi: CHỈ tham chiếu tới object trên
     * storage, để {@link MessageGcJob} còn xoá được tệp khi hết hạn giữ. Mọi nội dung
     * người dùng từng thấy — tên tệp, danh thiếp, vị trí, link preview, người được
     * nhắc — không được nằm lại trong DB và các bản backup (rà soát DB 2026-09-26).
     *
     * @return {@code null} khi tin không kèm tệp
     */
    public MessageMetadata withOnlyStorageReference() {
        if (attachmentId == null && attachmentObjectKey == null) {
            return null;
        }
        var kept = new MessageMetadata();
        kept.attachmentId = attachmentId;
        kept.attachmentObjectKey = attachmentObjectKey;
        return kept;
    }

    public String getAttachmentUrl() { return attachmentUrl; }
    public void setAttachmentUrl(String attachmentUrl) { this.attachmentUrl = attachmentUrl; }

    public String getAttachmentMime() { return attachmentMime; }
    public void setAttachmentMime(String attachmentMime) { this.attachmentMime = attachmentMime; }

    public Long getAttachmentSize() { return attachmentSize; }
    public void setAttachmentSize(Long attachmentSize) { this.attachmentSize = attachmentSize; }

    public String getAttachmentName() { return attachmentName; }
    public void setAttachmentName(String attachmentName) { this.attachmentName = attachmentName; }

    public Integer getAttachmentWidth() { return attachmentWidth; }
    public void setAttachmentWidth(Integer attachmentWidth) { this.attachmentWidth = attachmentWidth; }

    public Integer getAttachmentHeight() { return attachmentHeight; }
    public void setAttachmentHeight(Integer attachmentHeight) { this.attachmentHeight = attachmentHeight; }

    public Long getAttachmentDurationMs() { return attachmentDurationMs; }
    public void setAttachmentDurationMs(Long attachmentDurationMs) { this.attachmentDurationMs = attachmentDurationMs; }

    public String getAttachmentId() { return attachmentId; }
    public void setAttachmentId(String attachmentId) { this.attachmentId = attachmentId; }

    public String getAttachmentObjectKey() { return attachmentObjectKey; }
    public void setAttachmentObjectKey(String attachmentObjectKey) { this.attachmentObjectKey = attachmentObjectKey; }

    public String getStickerId() { return stickerId; }
    public void setStickerId(String stickerId) { this.stickerId = stickerId; }

    public String getContactUserId() { return contactUserId; }
    public void setContactUserId(String contactUserId) { this.contactUserId = contactUserId; }

    public String getContactUsername() { return contactUsername; }
    public void setContactUsername(String contactUsername) { this.contactUsername = contactUsername; }

    public String getContactDisplayName() { return contactDisplayName; }
    public void setContactDisplayName(String contactDisplayName) { this.contactDisplayName = contactDisplayName; }

    public String getContactAvatarUrl() { return contactAvatarUrl; }
    public void setContactAvatarUrl(String contactAvatarUrl) { this.contactAvatarUrl = contactAvatarUrl; }

    public String getLinkTitle() { return linkTitle; }
    public void setLinkTitle(String linkTitle) { this.linkTitle = linkTitle; }

    public String getLinkDescription() { return linkDescription; }
    public void setLinkDescription(String linkDescription) { this.linkDescription = linkDescription; }

    public String getLinkImageUrl() { return linkImageUrl; }
    public void setLinkImageUrl(String linkImageUrl) { this.linkImageUrl = linkImageUrl; }

    public String getLinkSiteName() { return linkSiteName; }
    public void setLinkSiteName(String linkSiteName) { this.linkSiteName = linkSiteName; }

    public String getAppointmentId() { return appointmentId; }
    public void setAppointmentId(String appointmentId) { this.appointmentId = appointmentId; }

    public Double getLocationLat() { return locationLat; }
    public void setLocationLat(Double locationLat) { this.locationLat = locationLat; }

    public Double getLocationLng() { return locationLng; }
    public void setLocationLng(Double locationLng) { this.locationLng = locationLng; }

    public String getLocationLabel() { return locationLabel; }
    public void setLocationLabel(String locationLabel) { this.locationLabel = locationLabel; }

    public String getLocationAddress() { return locationAddress; }
    public void setLocationAddress(String locationAddress) { this.locationAddress = locationAddress; }

    public String getPollId() { return pollId; }
    public void setPollId(String pollId) { this.pollId = pollId; }

    public List<String> getMentionedUserIds() { return mentionedUserIds; }
    public void setMentionedUserIds(List<String> mentionedUserIds) { this.mentionedUserIds = mentionedUserIds; }

    public Boolean getMentionsAll() { return mentionsAll; }
    public void setMentionsAll(Boolean mentionsAll) { this.mentionsAll = mentionsAll; }

    public MessageTextFormat getTextFormat() { return textFormat; }
    public void setTextFormat(MessageTextFormat textFormat) { this.textFormat = textFormat; }

    public String getCallId() { return callId; }
    public void setCallId(String callId) { this.callId = callId; }

    public String getCallMediaType() { return callMediaType; }
    public void setCallMediaType(String callMediaType) { this.callMediaType = callMediaType; }

    public String getCallOutcome() { return callOutcome; }
    public void setCallOutcome(String callOutcome) { this.callOutcome = callOutcome; }

    public Integer getCallDurationSeconds() { return callDurationSeconds; }
    public void setCallDurationSeconds(Integer callDurationSeconds) { this.callDurationSeconds = callDurationSeconds; }

    public String getCallInitiatorId() { return callInitiatorId; }
    public void setCallInitiatorId(String callInitiatorId) { this.callInitiatorId = callInitiatorId; }
}
