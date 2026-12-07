package com.example.chat.chat.call;

import jakarta.persistence.Column;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Embeddable;
import jakarta.persistence.Entity;
import jakarta.persistence.Table;

import java.io.Serializable;
import java.time.Instant;
import java.util.Objects;

/**
 * Feature 017 — Một người trong một cuộc gọi. Ghi lần vào/rời mới nhất (không
 * lưu từng lượt vào-ra — đủ cho giai đoạn 1). {@code disconnectedAt} là mốc bắt
 * đầu grace 30s khi rớt kết nối (FR-012); NULL = đang kết nối ổn.
 */
@Entity
@Table(name = "call_participants")
public class CallParticipantEntity {

    public static final String STATE_INVITED = "invited";
    public static final String STATE_JOINED = "joined";
    public static final String STATE_LEFT = "left";
    public static final String STATE_DECLINED = "declined";
    public static final String STATE_MISSED = "missed";

    @Embeddable
    public static class Key implements Serializable {
        @Column(name = "call_id", length = 64)
        private String callId;

        @Column(name = "user_id", length = 64)
        private String userId;

        public Key() {}

        public Key(String callId, String userId) {
            this.callId = callId;
            this.userId = userId;
        }

        public String getCallId() { return callId; }
        public String getUserId() { return userId; }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (!(o instanceof Key key)) return false;
            return Objects.equals(callId, key.callId) && Objects.equals(userId, key.userId);
        }

        @Override
        public int hashCode() {
            return Objects.hash(callId, userId);
        }
    }

    @EmbeddedId
    private Key key;

    @Column(nullable = false, length = 12)
    private String state;

    @Column(name = "joined_at")
    private Instant joinedAt;

    @Column(name = "left_at")
    private Instant leftAt;

    @Column(name = "disconnected_at")
    private Instant disconnectedAt;

    public CallParticipantEntity() {}

    public CallParticipantEntity(String callId, String userId, String state) {
        this.key = new Key(callId, userId);
        this.state = state;
    }

    public Key getKey() { return key; }
    public String getCallId() { return key.getCallId(); }
    public String getUserId() { return key.getUserId(); }
    public String getState() { return state; }
    public Instant getJoinedAt() { return joinedAt; }
    public Instant getLeftAt() { return leftAt; }
    public Instant getDisconnectedAt() { return disconnectedAt; }

    public void setState(String state) { this.state = state; }
    public void setJoinedAt(Instant joinedAt) { this.joinedAt = joinedAt; }
    public void setLeftAt(Instant leftAt) { this.leftAt = leftAt; }
    public void setDisconnectedAt(Instant disconnectedAt) { this.disconnectedAt = disconnectedAt; }
}
