-- Feature 016: Đổi tên gợi nhớ (conversation nicknames)
CREATE TABLE conversation_nicknames (
    conversation_id VARCHAR(40) NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
    user_id VARCHAR(40) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    target_id VARCHAR(40) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    nickname VARCHAR(128) NOT NULL,
    PRIMARY KEY (conversation_id, user_id, target_id)
);

CREATE INDEX idx_conversation_nicknames_viewer ON conversation_nicknames (user_id);
