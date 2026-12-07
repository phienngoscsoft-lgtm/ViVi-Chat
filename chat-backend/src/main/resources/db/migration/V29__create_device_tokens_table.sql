CREATE TABLE device_tokens (
    token VARCHAR(500) PRIMARY KEY,
    user_id VARCHAR(128) NOT NULL,
    platform VARCHAR(50) NOT NULL,
    last_seen_at TIMESTAMP NOT NULL,
    CONSTRAINT fk_device_tokens_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE INDEX idx_device_tokens_user_id ON device_tokens(user_id);
