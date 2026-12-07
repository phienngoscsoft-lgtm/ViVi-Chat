-- Giai đoạn 2: schema khởi tạo cho users / conversations / messages.
-- Dùng varchar id (prefix "u_", "c_", "m_") để giữ tương thích với client hiện có.

CREATE TABLE users (
    id              varchar(40)  PRIMARY KEY,
    username        varchar(64)  NOT NULL UNIQUE,
    password_hash   varchar(255) NOT NULL,
    display_name    varchar(128) NOT NULL,
    avatar_url      varchar(512),
    created_at      timestamptz  NOT NULL DEFAULT now(),
    updated_at      timestamptz
);

CREATE INDEX idx_users_username_lower ON users (LOWER(username));

CREATE TABLE conversations (
    id           varchar(40)  PRIMARY KEY,
    type         varchar(8)   NOT NULL CHECK (type IN ('dm', 'room')),
    dm_key       varchar(96)  UNIQUE,
    name         varchar(128),
    created_by   varchar(40)  REFERENCES users(id),
    created_at   timestamptz  NOT NULL DEFAULT now()
);

CREATE INDEX idx_conversations_type ON conversations (type);

CREATE TABLE conversation_members (
    conversation_id        varchar(40) NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
    user_id                varchar(40) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    role                   varchar(16) NOT NULL DEFAULT 'member',
    joined_at              timestamptz NOT NULL DEFAULT now(),
    last_read_message_id   varchar(40),
    PRIMARY KEY (conversation_id, user_id)
);

CREATE INDEX idx_members_user ON conversation_members (user_id);

CREATE TABLE messages (
    id                  varchar(40)  PRIMARY KEY,
    conversation_id     varchar(40)  NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
    sender_id           varchar(40)  NOT NULL REFERENCES users(id),
    client_message_id   varchar(64),
    content_type        varchar(16)  NOT NULL DEFAULT 'text',
    text                text,
    attachment_url      varchar(512),
    created_at          timestamptz  NOT NULL DEFAULT now(),
    edited_at           timestamptz,
    deleted_at          timestamptz
);

CREATE INDEX idx_messages_conversation_created_desc
    ON messages (conversation_id, created_at DESC);

CREATE INDEX idx_messages_sender_created_desc
    ON messages (sender_id, created_at DESC);

CREATE UNIQUE INDEX uniq_messages_sender_client_id
    ON messages (sender_id, client_message_id)
    WHERE client_message_id IS NOT NULL;
