package com.example.chat.chat.forward;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

/**
 * Lưu kết quả 1 batch forward để idempotent retry (FR-027). Khoá idempotency:
 * `(caller_user_id, client_batch_id)` — UNIQUE INDEX trong V9 migration.
 * `response_json` là snapshot response trả lần đầu — retry sẽ deserialize và
 * trả lại chính xác kết quả đó.
 */
@Entity
@Table(name = "message_forward_batches")
public class MessageForwardBatchEntity {

    @Id
    private String id;

    @Column(name = "caller_user_id", nullable = false, length = 40)
    private String callerUserId;

    @Column(name = "client_batch_id", nullable = false, length = 64)
    private String clientBatchId;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "messages_count", nullable = false)
    private int messagesCount;

    @Column(name = "recipients_count", nullable = false)
    private int recipientsCount;

    @Column(name = "response_json", nullable = false, columnDefinition = "text")
    private String responseJson;

    protected MessageForwardBatchEntity() {}

    public MessageForwardBatchEntity(String id, String callerUserId, String clientBatchId,
                                     Instant createdAt, int messagesCount,
                                     int recipientsCount, String responseJson) {
        this.id = id;
        this.callerUserId = callerUserId;
        this.clientBatchId = clientBatchId;
        this.createdAt = createdAt;
        this.messagesCount = messagesCount;
        this.recipientsCount = recipientsCount;
        this.responseJson = responseJson;
    }

    public String getId() { return id; }
    public String getCallerUserId() { return callerUserId; }
    public String getClientBatchId() { return clientBatchId; }
    public Instant getCreatedAt() { return createdAt; }
    public int getMessagesCount() { return messagesCount; }
    public int getRecipientsCount() { return recipientsCount; }
    public String getResponseJson() { return responseJson; }
}
