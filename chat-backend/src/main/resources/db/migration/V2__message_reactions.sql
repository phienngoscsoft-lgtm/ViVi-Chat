-- Reactions trên message. Mô hình 1 user / 1 reaction / 1 message (Zalo-style):
-- PK ghép (message_id, user_id) → tự đảm bảo duy nhất, đổi emoji = update tại chỗ.

CREATE TABLE message_reactions (
    message_id   varchar(40)  NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
    user_id      varchar(40)  NOT NULL REFERENCES users(id)    ON DELETE CASCADE,
    emoji        varchar(16)  NOT NULL,
    created_at   timestamptz  NOT NULL DEFAULT now(),
    PRIMARY KEY (message_id, user_id)
);

CREATE INDEX idx_message_reactions_message ON message_reactions (message_id);
