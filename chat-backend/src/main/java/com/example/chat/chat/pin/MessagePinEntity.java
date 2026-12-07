package com.example.chat.chat.pin;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

@Entity
@Table(name = "message_pins")
public class MessagePinEntity {

    @Id
    @Column(name = "message_id", length = 40)
    private String messageId;

    @Column(name = "conversation_id", nullable = false, length = 40)
    private String conversationId;

    @Column(name = "pinned_by", nullable = false, length = 40)
    private String pinnedBy;

    @Column(name = "pinned_at", nullable = false)
    private Instant pinnedAt;

    protected MessagePinEntity() {}

    public MessagePinEntity(String messageId, String conversationId, String pinnedBy, Instant pinnedAt) {
        this.messageId = messageId;
        this.conversationId = conversationId;
        this.pinnedBy = pinnedBy;
        this.pinnedAt = pinnedAt;
    }

    public String getMessageId() { return messageId; }
    public String getConversationId() { return conversationId; }
    public String getPinnedBy() { return pinnedBy; }
    public Instant getPinnedAt() { return pinnedAt; }
}
