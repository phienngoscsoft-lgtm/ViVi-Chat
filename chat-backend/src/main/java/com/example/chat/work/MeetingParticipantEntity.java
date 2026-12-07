package com.example.chat.work;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Entity;
import jakarta.persistence.Table;

import java.io.Serializable;
import java.util.Objects;

@Entity
@Table(name = "meeting_participants")
public class MeetingParticipantEntity {

    @EmbeddedId
    private Key id;

    @Column(nullable = false, length = 16)
    private String status = "pending"; // pending, accepted, declined

    protected MeetingParticipantEntity() {}

    public MeetingParticipantEntity(String meetingId, String userId, String status) {
        this.id = new Key(meetingId, userId);
        this.status = status;
    }

    public MeetingParticipant toDomain() {
        return new MeetingParticipant(id.getMeetingId(), id.getUserId(), status);
    }

    public Key getId() { return id; }
    public String getMeetingId() { return id.getMeetingId(); }
    public String getUserId() { return id.getUserId(); }
    public String getStatus() { return status; }

    public void setStatus(String status) { this.status = status; }

    @Embeddable
    public static class Key implements Serializable {

        @Column(name = "meeting_id", length = 40)
        private String meetingId;

        @Column(name = "user_id", length = 40)
        private String userId;

        protected Key() {}

        public Key(String meetingId, String userId) {
            this.meetingId = meetingId;
            this.userId = userId;
        }

        public String getMeetingId() { return meetingId; }
        public String getUserId() { return userId; }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (!(o instanceof Key k)) return false;
            return Objects.equals(meetingId, k.meetingId) && Objects.equals(userId, k.userId);
        }

        @Override
        public int hashCode() {
            return Objects.hash(meetingId, userId);
        }
    }
}
