package com.example.chat.work;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

@Entity
@Table(name = "meetings")
public class MeetingEntity {

    @Id
    private String id;

    @Column(nullable = false, length = 255)
    private String title;

    @Column(columnDefinition = "TEXT")
    private String description;

    @Column(name = "start_time", nullable = false)
    private Instant startTime;

    @Column(name = "end_time", nullable = false)
    private Instant endTime;

    @Column(length = 255)
    private String location;

    @Column(name = "conversation_id")
    private String conversationId;

    @Column(name = "creator_id", nullable = false)
    private String creatorId;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    protected MeetingEntity() {}

    public MeetingEntity(String id, String title, String description, Instant startTime, Instant endTime,
                         String location, String conversationId, String creatorId, Instant createdAt) {
        this.id = id;
        this.title = title;
        this.description = description;
        this.startTime = startTime;
        this.endTime = endTime;
        this.location = location;
        this.conversationId = conversationId;
        this.creatorId = creatorId;
        this.createdAt = createdAt;
    }

    public Meeting toDomain() {
        return new Meeting(id, title, description, startTime, endTime, location, conversationId, creatorId, createdAt);
    }

    public String getId() { return id; }
    public String getTitle() { return title; }
    public String getDescription() { return description; }
    public Instant getStartTime() { return startTime; }
    public Instant getEndTime() { return endTime; }
    public String getLocation() { return location; }
    public String getConversationId() { return conversationId; }
    public String getCreatorId() { return creatorId; }
    public Instant getCreatedAt() { return createdAt; }

    public void setTitle(String title) { this.title = title; }
    public void setDescription(String description) { this.description = description; }
    public void setStartTime(Instant startTime) { this.startTime = startTime; }
    public void setEndTime(Instant endTime) { this.endTime = endTime; }
    public void setLocation(String location) { this.location = location; }
}
