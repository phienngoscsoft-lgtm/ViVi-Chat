-- Feature 003 — Forward batch idempotency.
-- response_json lưu snapshot response để retry với cùng client_batch_id trả về
-- chính xác kết quả lần đầu.

CREATE TABLE message_forward_batches (
    id                varchar(40)  PRIMARY KEY,
    caller_user_id    varchar(40)  NOT NULL REFERENCES users(id),
    client_batch_id   varchar(64)  NOT NULL,
    created_at        timestamptz  NOT NULL DEFAULT now(),
    messages_count    integer      NOT NULL,
    recipients_count  integer      NOT NULL,
    response_json     text         NOT NULL
);

CREATE UNIQUE INDEX idx_forward_batches_caller_client
    ON message_forward_batches (caller_user_id, client_batch_id);
