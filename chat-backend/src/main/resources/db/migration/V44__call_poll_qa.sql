-- V44 — Feature 022: Bình chọn & Hỏi–Đáp TRONG cuộc gọi (GĐ3 call-upgrade).
-- Tách khỏi feature poll-hội-thoại (V42 polls) vì khác vòng đời: scope theo
-- call_id, host-only, khoá phiếu sau submit, tự đóng khi cuộc gọi kết thúc.
-- Quy ước id/thời gian theo tiền lệ V42/V43.

CREATE TABLE call_polls (
    id          VARCHAR(64) PRIMARY KEY,               -- cpoll_<ULID>
    call_id     VARCHAR(64) NOT NULL REFERENCES calls(id) ON DELETE CASCADE,
    creator_id  VARCHAR(64) NOT NULL REFERENCES users(id),  -- phải = calls.initiator_id (kiểm ở service)
    question    VARCHAR(500) NOT NULL,
    poll_type   VARCHAR(8)  NOT NULL CHECK (poll_type IN ('single', 'multiple')),
    closed      BOOLEAN     NOT NULL DEFAULT false,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    closed_at   TIMESTAMPTZ
);

CREATE INDEX idx_call_polls_call ON call_polls(call_id);

CREATE TABLE call_poll_options (
    id        VARCHAR(64) PRIMARY KEY,                 -- cpopt_<ULID>
    poll_id   VARCHAR(64) NOT NULL REFERENCES call_polls(id) ON DELETE CASCADE,
    text      VARCHAR(200) NOT NULL,
    position  INTEGER NOT NULL DEFAULT 0
);

CREATE INDEX idx_call_poll_options_poll ON call_poll_options(poll_id, position);

CREATE TABLE call_poll_votes (
    poll_id    VARCHAR(64) NOT NULL REFERENCES call_polls(id) ON DELETE CASCADE,
    option_id  VARCHAR(64) NOT NULL REFERENCES call_poll_options(id) ON DELETE CASCADE,
    user_id    VARCHAR(64) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (option_id, user_id)  -- idempotent theo phương án + người
);

-- Phục vụ kiểm "user đã bỏ phiếu poll này chưa" (khoá sau submit) + tổng hợp kết quả.
CREATE INDEX idx_call_poll_votes_poll_user ON call_poll_votes(poll_id, user_id);

CREATE TABLE call_questions (
    id           VARCHAR(64) PRIMARY KEY,              -- cq_<ULID>
    call_id      VARCHAR(64) NOT NULL REFERENCES calls(id) ON DELETE CASCADE,
    asker_id     VARCHAR(64) NOT NULL REFERENCES users(id),
    text         VARCHAR(1000) NOT NULL,
    answered     BOOLEAN     NOT NULL DEFAULT false,
    answered_at  TIMESTAMPTZ,
    upvote_count INTEGER     NOT NULL DEFAULT 0,        -- denormalize; nguồn sự thật là call_question_upvotes
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_call_questions_call ON call_questions(call_id, created_at);

CREATE TABLE call_question_upvotes (
    question_id VARCHAR(64) NOT NULL REFERENCES call_questions(id) ON DELETE CASCADE,
    user_id     VARCHAR(64) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (question_id, user_id)  -- idempotent 1 upvote/người/câu
);
