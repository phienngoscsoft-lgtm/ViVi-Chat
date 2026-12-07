package com.example.chat.chat.appointment;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

@Entity
@Table(name = "appointments")
public class AppointmentEntity {

    @Id
    @Column(length = 40)
    private String id;

    @Column(name = "conversation_id", nullable = false, length = 40)
    private String conversationId;

    @Column(name = "creator_id", nullable = false, length = 40)
    private String creatorId;

    @Column(nullable = false, length = 255)
    private String title;

    @Column(name = "appointment_time", nullable = false)
    private Instant appointmentTime;

    @Column(name = "repeat_type", nullable = false, length = 16)
    private String repeatType; // none, daily, weekly, monthly

    @Column(nullable = false, length = 16)
    private String status; // active, cancelled, completed

    @Column(name = "remind_all", nullable = false)
    private boolean remindAll;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    public AppointmentEntity() {}

    public AppointmentEntity(String id, String conversationId, String creatorId, String title,
                             Instant appointmentTime, String repeatType, String status,
                             boolean remindAll, Instant createdAt, Instant updatedAt) {
        this.id = id;
        this.conversationId = conversationId;
        this.creatorId = creatorId;
        this.title = title;
        this.appointmentTime = appointmentTime;
        this.repeatType = repeatType;
        this.status = status;
        this.remindAll = remindAll;
        this.createdAt = createdAt;
        this.updatedAt = updatedAt;
    }

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }

    public String getConversationId() { return conversationId; }
    public void setConversationId(String conversationId) { this.conversationId = conversationId; }

    public String getCreatorId() { return creatorId; }
    public void setCreatorId(String creatorId) { this.creatorId = creatorId; }

    public String getTitle() { return title; }
    public void setTitle(String title) { this.title = title; }

    public Instant getAppointmentTime() { return appointmentTime; }
    public void setAppointmentTime(Instant appointmentTime) { this.appointmentTime = appointmentTime; }

    public String getRepeatType() { return repeatType; }
    public void setRepeatType(String repeatType) { this.repeatType = repeatType; }

    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }

    public boolean isRemindAll() { return remindAll; }
    public void setRemindAll(boolean remindAll) { this.remindAll = remindAll; }

    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }

    public Instant getUpdatedAt() { return updatedAt; }
    public void setUpdatedAt(Instant updatedAt) { this.updatedAt = updatedAt; }
}
