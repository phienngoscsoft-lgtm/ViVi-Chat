package com.example.chat.chat.pin;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

@Entity
@Table(name = "message_pin_events")
public class MessagePinEventEntity {

    @Id
    private String id;

    @Column(name = "conversation_id", nullable = false, length = 40)
    private String conversationId;

    @Column(name = "message_id", nullable = false, length = 40)
    private String messageId;

    @Column(name = "actor_id", nullable = false, length = 40)
    private String actorId;

    @Column(nullable = false, length = 8)
    private String action;

    @Column(name = "message_preview", nullable = false, length = 200)
    private String messagePreview;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    protected MessagePinEventEntity() {}

    public MessagePinEventEntity(String id, String conversationId, String messageId,
                                 String actorId, String action, String messagePreview,
                                 Instant createdAt) {
        this.id = id;
        this.conversationId = conversationId;
        this.messageId = messageId;
        this.actorId = actorId;
        this.action = action;
        this.messagePreview = messagePreview;
        this.createdAt = createdAt;
    }

    public String getId() { return id; }
    public String getConversationId() { return conversationId; }
    public String getMessageId() { return messageId; }
    public String getActorId() { return actorId; }
    public String getAction() { return action; }
    public String getMessagePreview() { return messagePreview; }
    public Instant getCreatedAt() { return createdAt; }
}
