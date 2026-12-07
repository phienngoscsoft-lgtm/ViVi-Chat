CREATE TABLE refresh_tokens (
    token       varchar(64) PRIMARY KEY,
    user_id     varchar(40) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    expires_at  timestamptz NOT NULL,
    created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_refresh_tokens_user_id ON refresh_tokens (user_id);
