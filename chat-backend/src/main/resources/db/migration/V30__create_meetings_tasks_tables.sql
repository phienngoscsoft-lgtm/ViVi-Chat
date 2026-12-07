-- V30 — Lịch họp và Nhiệm vụ (Meetings and Tasks)
-- Tạo bảng meetings, meeting_participants và tasks.

CREATE TABLE meetings (
    id               VARCHAR(40) PRIMARY KEY,
    title            VARCHAR(255) NOT NULL,
    description      TEXT,
    start_time       TIMESTAMPTZ NOT NULL,
    end_time         TIMESTAMPTZ NOT NULL,
    location         VARCHAR(255),
    conversation_id  VARCHAR(40) REFERENCES conversations(id) ON DELETE CASCADE,
    creator_id       VARCHAR(40) NOT NULL REFERENCES users(id),
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE meeting_participants (
    meeting_id  VARCHAR(40) NOT NULL REFERENCES meetings(id) ON DELETE CASCADE,
    user_id     VARCHAR(40) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    status      VARCHAR(16) NOT NULL DEFAULT 'pending', -- pending, accepted, declined
    PRIMARY KEY (meeting_id, user_id)
);

CREATE TABLE tasks (
    id               VARCHAR(40) PRIMARY KEY,
    title            VARCHAR(255) NOT NULL,
    description      TEXT,
    due_date         TIMESTAMPTZ,
    status           VARCHAR(16) NOT NULL DEFAULT 'todo', -- todo, in_progress, done
    conversation_id  VARCHAR(40) REFERENCES conversations(id) ON DELETE CASCADE,
    assignee_id      VARCHAR(40) NOT NULL REFERENCES users(id),
    creator_id       VARCHAR(40) NOT NULL REFERENCES users(id),
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    completed_at     TIMESTAMPTZ
);

CREATE INDEX idx_meetings_creator ON meetings(creator_id);
CREATE INDEX idx_meetings_start_time ON meetings(start_time);
CREATE INDEX idx_tasks_assignee_status ON tasks(assignee_id, status);
CREATE INDEX idx_tasks_due_date ON tasks(due_date);
