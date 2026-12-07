-- Feature 003 — Forward metadata.
-- forwarded_from_message_id KHÔNG có FK constraint vì tin gốc có thể ở DM mà
-- recipient không phải member → chỉ là pointer audit, không join thông thường.

ALTER TABLE messages
    ADD COLUMN forwarded_from_message_id varchar(40),
    ADD COLUMN forward_batch_id          varchar(40);

CREATE INDEX idx_messages_forwarded_from ON messages (forwarded_from_message_id)
    WHERE forwarded_from_message_id IS NOT NULL;

CREATE INDEX idx_messages_forward_batch ON messages (forward_batch_id)
    WHERE forward_batch_id IS NOT NULL;
