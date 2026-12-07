package com.example.chat.audit;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

/** Một dòng {@code audit_events} (V84). Bất biến — không có setter. */
@Entity
@Table(name = "audit_events")
public class AuditEventEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "occurred_at", nullable = false)
    private Instant occurredAt;

    @Enumerated(EnumType.STRING)
    @Column(name = "action", nullable = false, length = 64)
    private AuditAction action;

    @Enumerated(EnumType.STRING)
    @Column(name = "outcome", nullable = false, length = 16)
    private AuditOutcome outcome;

    @Column(name = "actor_user_id", length = 40)
    private String actorUserId;

    @Column(name = "actor_username", length = 64)
    private String actorUsername;

    @Column(name = "target_user_id", length = 40)
    private String targetUserId;

    @Column(name = "target_label", length = 255)
    private String targetLabel;

    @Column(name = "detail", length = 500)
    private String detail;

    @Column(name = "ip_address", length = 64)
    private String ipAddress;

    @Column(name = "user_agent", length = 255)
    private String userAgent;

    protected AuditEventEntity() {}

    @SuppressWarnings("java:S107") // một dòng nhật ký vốn có chừng này cột
    AuditEventEntity(Instant occurredAt, AuditAction action, AuditOutcome outcome,
                     String actorUserId, String actorUsername, String targetUserId,
                     String targetLabel, String detail, String ipAddress, String userAgent) {
        this.occurredAt = occurredAt;
        this.action = action;
        this.outcome = outcome;
        this.actorUserId = actorUserId;
        this.actorUsername = actorUsername;
        this.targetUserId = targetUserId;
        this.targetLabel = targetLabel;
        this.detail = detail;
        this.ipAddress = ipAddress;
        this.userAgent = userAgent;
    }

    public Long getId() { return id; }
    public Instant getOccurredAt() { return occurredAt; }
    public AuditAction getAction() { return action; }
    public AuditOutcome getOutcome() { return outcome; }
    public String getActorUserId() { return actorUserId; }
    public String getActorUsername() { return actorUsername; }
    public String getTargetUserId() { return targetUserId; }
    public String getTargetLabel() { return targetLabel; }
    public String getDetail() { return detail; }
    public String getIpAddress() { return ipAddress; }
    public String getUserAgent() { return userAgent; }
}
