package com.example.chat.work;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

@Entity
@Table(name = "tasks")
public class TaskEntity {

    @Id
    private String id;

    @Column(nullable = false, length = 255)
    private String title;

    @Column(columnDefinition = "TEXT")
    private String description;

    @Column(name = "due_date")
    private Instant dueDate;

    @Column(nullable = false, length = 16)
    private String status = "todo"; // todo, in_progress, done

    @Column(name = "conversation_id")
    private String conversationId;

    @Column(name = "assignee_id", nullable = false)
    private String assigneeId;

    @Column(name = "creator_id", nullable = false)
    private String creatorId;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "completed_at")
    private Instant completedAt;

    protected TaskEntity() {}

    public TaskEntity(String id, String title, String description, Instant dueDate, String status,
                      String conversationId, String assigneeId, String creatorId, Instant createdAt) {
        this.id = id;
        this.title = title;
        this.description = description;
        this.dueDate = dueDate;
        this.status = status;
        this.conversationId = conversationId;
        this.assigneeId = assigneeId;
        this.creatorId = creatorId;
        this.createdAt = createdAt;
    }

    public Task toDomain() {
        return new Task(id, title, description, dueDate, status, conversationId, assigneeId, creatorId, createdAt, completedAt);
    }

    public String getId() { return id; }
    public String getTitle() { return title; }
    public String getDescription() { return description; }
    public Instant getDueDate() { return dueDate; }
    public String getStatus() { return status; }
    public String getConversationId() { return conversationId; }
    public String getAssigneeId() { return assigneeId; }
    public String getCreatorId() { return creatorId; }
    public Instant getCreatedAt() { return createdAt; }
    public Instant getCompletedAt() { return completedAt; }

    public void setTitle(String title) { this.title = title; }
    public void setDescription(String description) { this.description = description; }
    public void setDueDate(Instant dueDate) { this.dueDate = dueDate; }
    public void setStatus(String status) {
        this.status = status;
        if ("done".equals(status)) {
            this.completedAt = Instant.now();
        } else {
            this.completedAt = null;
        }
    }
}
