-- V21 — Feature 015 — Nhắc Hẹn (Appointment/Reminder)
-- Tạo bảng appointments và bảng gán thành viên tương ứng, sau đó bổ sung liên kết mềm vào bảng messages.

CREATE TABLE appointments (
    id               VARCHAR(64) PRIMARY KEY,
    conversation_id  VARCHAR(64) NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
    creator_id       VARCHAR(64) NOT NULL REFERENCES users(id),
    title            VARCHAR(255) NOT NULL,
    appointment_time TIMESTAMPTZ NOT NULL,
    repeat_type      VARCHAR(16) NOT NULL DEFAULT 'none', -- none, daily, weekly, monthly
    status           VARCHAR(16) NOT NULL DEFAULT 'active', -- active, cancelled, completed
    remind_all       BOOLEAN NOT NULL DEFAULT true,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE appointment_assignees (
    appointment_id  VARCHAR(64) NOT NULL REFERENCES appointments(id) ON DELETE CASCADE,
    user_id         VARCHAR(64) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    PRIMARY KEY (appointment_id, user_id)
);

CREATE INDEX idx_appointments_time_status 
    ON appointments(appointment_time, status) 
    WHERE status = 'active';

ALTER TABLE messages 
    ADD COLUMN appointment_id VARCHAR(64);
