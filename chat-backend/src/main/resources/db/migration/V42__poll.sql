-- V42 — Feature Bình Chọn (Poll)
-- Tạo bảng polls + poll_options + poll_votes. Tin nhắn tham chiếu poll mềm qua
-- messages.metadata->>'poll_id' (JSONB, không cần thêm cột).

CREATE TABLE polls (
    id               VARCHAR(64) PRIMARY KEY,
    conversation_id  VARCHAR(64) NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
    creator_id       VARCHAR(64) NOT NULL REFERENCES users(id),
    question         VARCHAR(500) NOT NULL,
    allow_multiple   BOOLEAN NOT NULL DEFAULT false,
    closed           BOOLEAN NOT NULL DEFAULT false,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE poll_options (
    id        VARCHAR(64) PRIMARY KEY,
    poll_id   VARCHAR(64) NOT NULL REFERENCES polls(id) ON DELETE CASCADE,
    text      VARCHAR(200) NOT NULL,
    position  INTEGER NOT NULL DEFAULT 0
);

CREATE INDEX idx_poll_options_poll ON poll_options(poll_id, position);

CREATE TABLE poll_votes (
    poll_id    VARCHAR(64) NOT NULL REFERENCES polls(id) ON DELETE CASCADE,
    option_id  VARCHAR(64) NOT NULL REFERENCES poll_options(id) ON DELETE CASCADE,
    user_id    VARCHAR(64) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (option_id, user_id)
);

CREATE INDEX idx_poll_votes_poll_user ON poll_votes(poll_id, user_id);
