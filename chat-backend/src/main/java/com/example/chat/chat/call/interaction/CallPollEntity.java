package com.example.chat.chat.call.interaction;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

/**
 * Feature 022 — một bình chọn trong cuộc gọi. Scope theo {@code callId}. Phương
 * án ở {@link CallPollOptionEntity}, phiếu ở {@link CallPollVoteEntity}. Khác
 * poll-hội-thoại (V42): host-only, khoá phiếu sau submit, tự đóng khi call kết thúc.
 */
@Entity
@Table(name = "call_polls")
public class CallPollEntity {

    public static final String TYPE_SINGLE = "single";
    public static final String TYPE_MULTIPLE = "multiple";

    @Id
    @Column(length = 64)
    private String id;

    @Column(name = "call_id", nullable = false, length = 64)
    private String callId;

    @Column(name = "creator_id", nullable = false, length = 64)
    private String creatorId;

    @Column(nullable = false, length = 500)
    private String question;

    @Column(name = "poll_type", nullable = false, length = 8)
    private String pollType;

    @Column(nullable = false)
    private boolean closed;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "closed_at")
    private Instant closedAt;

    public CallPollEntity() {}

    public CallPollEntity(String id, String callId, String creatorId, String question,
                          String pollType, boolean closed, Instant createdAt, Instant closedAt) {
        this.id = id;
        this.callId = callId;
        this.creatorId = creatorId;
        this.question = question;
        this.pollType = pollType;
        this.closed = closed;
        this.createdAt = createdAt;
        this.closedAt = closedAt;
    }

    public boolean isMultiple() {
        return TYPE_MULTIPLE.equals(pollType);
    }

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }

    public String getCallId() { return callId; }
    public void setCallId(String callId) { this.callId = callId; }

    public String getCreatorId() { return creatorId; }
    public void setCreatorId(String creatorId) { this.creatorId = creatorId; }

    public String getQuestion() { return question; }
    public void setQuestion(String question) { this.question = question; }

    public String getPollType() { return pollType; }
    public void setPollType(String pollType) { this.pollType = pollType; }

    public boolean isClosed() { return closed; }
    public void setClosed(boolean closed) { this.closed = closed; }

    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }

    public Instant getClosedAt() { return closedAt; }
    public void setClosedAt(Instant closedAt) { this.closedAt = closedAt; }
}
