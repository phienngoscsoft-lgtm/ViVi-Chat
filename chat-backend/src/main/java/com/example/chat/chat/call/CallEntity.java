package com.example.chat.chat.call;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

/**
 * Feature 017 — Một phiên gọi thoại/video thuộc về đúng một hội thoại.
 * Backend là nguồn sự thật vòng đời ({@code status}/{@code outcome});
 * LiveKit chỉ là media plane, room tên {@code call-<id>}.
 * Tin nhắn lịch sử tham chiếu qua {@code messages.metadata.call} + {@code messageId}
 * (guard đúng 1 tin nhắn/cuộc gọi — FR-007).
 */
@Entity
@Table(name = "calls")
public class CallEntity {

    /** Trạng thái sống của cuộc gọi. */
    public static final String STATUS_RINGING = "ringing";
    public static final String STATUS_ACTIVE = "active";
    public static final String STATUS_ENDED = "ended";

    /** Kết cục khi {@code status=ended}. */
    public static final String OUTCOME_COMPLETED = "completed";
    public static final String OUTCOME_MISSED = "missed";
    public static final String OUTCOME_DECLINED = "declined";
    public static final String OUTCOME_CANCELLED = "cancelled";
    public static final String OUTCOME_BUSY = "busy";
    public static final String OUTCOME_DISCONNECTED = "disconnected";

    public static final String MEDIA_AUDIO = "audio";
    public static final String MEDIA_VIDEO = "video";

    @Id
    @Column(length = 64)
    private String id;

    @Column(name = "conversation_id", nullable = false, length = 64)
    private String conversationId;

    @Column(name = "initiator_id", nullable = false, length = 64)
    private String initiatorId;

    @Column(name = "media_type", nullable = false, length = 8)
    private String mediaType;

    @Column(nullable = false, length = 8)
    private String status;

    @Column(length = 16)
    private String outcome;

    @Column(name = "ring_started_at", nullable = false)
    private Instant ringStartedAt;

    @Column(name = "answered_at")
    private Instant answeredAt;

    @Column(name = "ended_at")
    private Instant endedAt;

    @Column(name = "message_id", length = 64)
    private String messageId;

    public CallEntity() {}

    public CallEntity(String id, String conversationId, String initiatorId,
                      String mediaType, Instant ringStartedAt) {
        this.id = id;
        this.conversationId = conversationId;
        this.initiatorId = initiatorId;
        this.mediaType = mediaType;
        this.status = STATUS_RINGING;
        this.ringStartedAt = ringStartedAt;
    }

    /** Tên room LiveKit tương ứng — liên kết mềm, không FK (research R5). */
    public String livekitRoomName() {
        return "call-" + id;
    }

    public boolean isLive() {
        return STATUS_RINGING.equals(status) || STATUS_ACTIVE.equals(status);
    }

    public String getId() { return id; }
    public String getConversationId() { return conversationId; }
    public String getInitiatorId() { return initiatorId; }
    public String getMediaType() { return mediaType; }
    public String getStatus() { return status; }
    public String getOutcome() { return outcome; }
    public Instant getRingStartedAt() { return ringStartedAt; }
    public Instant getAnsweredAt() { return answeredAt; }
    public Instant getEndedAt() { return endedAt; }
    public String getMessageId() { return messageId; }

    public void setStatus(String status) { this.status = status; }
    public void setOutcome(String outcome) { this.outcome = outcome; }
    public void setAnsweredAt(Instant answeredAt) { this.answeredAt = answeredAt; }
    public void setEndedAt(Instant endedAt) { this.endedAt = endedAt; }
    public void setMessageId(String messageId) { this.messageId = messageId; }
}
