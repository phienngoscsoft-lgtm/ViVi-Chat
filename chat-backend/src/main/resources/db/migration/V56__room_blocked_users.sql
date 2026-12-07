-- Feature: Chặn khỏi nhóm (Group Block List)
CREATE TABLE room_blocked_users (
    conversation_id VARCHAR(40) NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
    user_id         VARCHAR(40) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    blocked_by      VARCHAR(40) NOT NULL REFERENCES users(id),
    blocked_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (conversation_id, user_id)
);

CREATE INDEX idx_room_blocked_users_room ON room_blocked_users(conversation_id);

COMMENT ON TABLE room_blocked_users IS 'Danh sách người dùng bị chặn khỏi nhóm chat';
