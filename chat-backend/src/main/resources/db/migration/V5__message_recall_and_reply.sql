-- Feature 003 — Message Actions
-- Recall metadata + reply ref (denormalized snapshot fields).

ALTER TABLE messages
    ADD COLUMN recalled_at              timestamptz,
    ADD COLUMN reply_to_message_id      varchar(40) REFERENCES messages(id) ON DELETE SET NULL,
    ADD COLUMN reply_to_snippet         varchar(80),
    ADD COLUMN reply_to_sender_name     varchar(128),
    ADD COLUMN reply_to_is_recalled     boolean NOT NULL DEFAULT false;

CREATE INDEX idx_messages_reply_to ON messages (reply_to_message_id)
    WHERE reply_to_message_id IS NOT NULL;

CREATE INDEX idx_messages_active ON messages (conversation_id, created_at DESC)
    WHERE deleted_at IS NULL AND recalled_at IS NULL;
