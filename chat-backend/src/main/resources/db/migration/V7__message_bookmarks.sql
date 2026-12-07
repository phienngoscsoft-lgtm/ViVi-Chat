-- Feature 003 — Personal bookmark ("Tin nhắn quan trọng").

CREATE TABLE message_bookmarks (
    user_id        varchar(40)  NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    message_id     varchar(40)  NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
    bookmarked_at  timestamptz  NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, message_id)
);

CREATE INDEX idx_bookmarks_user_time ON message_bookmarks (user_id, bookmarked_at DESC);
