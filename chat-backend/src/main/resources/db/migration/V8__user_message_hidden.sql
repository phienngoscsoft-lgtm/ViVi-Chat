-- Feature 003 — Delete-for-me persist.
-- Anti-join filter trong MessageRepository.findHistory:
--   LEFT JOIN user_message_hidden h ON h.user_id=:viewer AND h.message_id=m.id
--   WHERE h.user_id IS NULL

CREATE TABLE user_message_hidden (
    user_id     varchar(40)  NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    message_id  varchar(40)  NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
    hidden_at   timestamptz  NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, message_id)
);
