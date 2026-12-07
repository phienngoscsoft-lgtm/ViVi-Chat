-- Log lịch sử ghim/bỏ ghim — hiển thị như system message giữa timeline chat.
-- Snapshot `message_preview` để event vẫn đọc được nếu tin gốc bị xoá hoặc edit.

CREATE TABLE message_pin_events (
    id                varchar(40) PRIMARY KEY,
    conversation_id   varchar(40) NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
    message_id        varchar(40) NOT NULL REFERENCES messages(id)      ON DELETE CASCADE,
    actor_id          varchar(40) NOT NULL REFERENCES users(id),
    action            varchar(8)  NOT NULL CHECK (action IN ('pin','unpin')),
    message_preview   varchar(200) NOT NULL,
    created_at        timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_pin_events_conv_created
    ON message_pin_events (conversation_id, created_at);
