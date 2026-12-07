-- V26 — Resilient Background Task Processing table
CREATE TABLE background_tasks (
    id             VARCHAR(40) PRIMARY KEY,
    task_type      VARCHAR(50) NOT NULL,
    payload        TEXT NOT NULL,
    status         VARCHAR(20) NOT NULL DEFAULT 'PENDING',
    retry_count    INT NOT NULL DEFAULT 0,
    max_retries    INT NOT NULL DEFAULT 3,
    created_at     TIMESTAMPTZ NOT NULL,
    last_attempt   TIMESTAMPTZ,
    error_message  TEXT
);

CREATE INDEX idx_background_tasks_status_created_at ON background_tasks (status, created_at);
