-- V43 — Feature 017: Gọi thoại/video (LiveKit).
-- Backend là nguồn sự thật vòng đời cuộc gọi; LiveKit chỉ là media plane.
-- Tin nhắn lịch sử cuộc gọi tham chiếu mềm qua messages.metadata->'call'
-- (JSONB, không thêm cột — tiền lệ V42 poll).

CREATE TABLE calls (
    id               VARCHAR(64) PRIMARY KEY,           -- call_<ULID>, tên room LiveKit = call-<id>
    conversation_id  VARCHAR(64) NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
    initiator_id     VARCHAR(64) NOT NULL REFERENCES users(id),
    media_type       VARCHAR(8)  NOT NULL CHECK (media_type IN ('audio', 'video')),
    status           VARCHAR(8)  NOT NULL CHECK (status IN ('ringing', 'active', 'ended')),
    outcome          VARCHAR(16) CHECK (outcome IN
                         ('completed', 'missed', 'declined', 'cancelled', 'busy', 'disconnected')),
    ring_started_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    answered_at      TIMESTAMPTZ,
    ended_at         TIMESTAMPTZ,
    -- Tham chiếu MỀM (messages là partitioned table, PK (id, created_at) — không
    -- FK được). Guard: đúng 1 tin nhắn hệ thống/cuộc gọi (FR-007).
    message_id       VARCHAR(64),
    -- outcome bắt buộc khi đã kết thúc
    CONSTRAINT chk_calls_ended_has_outcome CHECK (status <> 'ended' OR outcome IS NOT NULL)
);

-- Một conversation chỉ có tối đa một cuộc gọi đang sống — chặn gọi trùng khi hai
-- người bấm gọi gần đồng thời (edge case spec); cuộc thứ hai join cuộc có sẵn.
CREATE UNIQUE INDEX uq_calls_live_per_conversation
    ON calls (conversation_id) WHERE status IN ('ringing', 'active');

CREATE INDEX idx_calls_conversation ON calls (conversation_id);

CREATE TABLE call_participants (
    call_id          VARCHAR(64) NOT NULL REFERENCES calls(id) ON DELETE CASCADE,
    user_id          VARCHAR(64) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    state            VARCHAR(12) NOT NULL CHECK (state IN
                         ('invited', 'joined', 'left', 'declined', 'missed')),
    joined_at        TIMESTAMPTZ,
    left_at          TIMESTAMPTZ,
    -- mốc bắt đầu grace 30s khi rớt kết nối (FR-012); NULL = đang kết nối ổn
    disconnected_at  TIMESTAMPTZ,
    PRIMARY KEY (call_id, user_id)
);

-- Busy-check theo tài khoản (FR-008): user bận ⇔ có row joined trong call đang sống.
CREATE INDEX idx_call_participants_user_live ON call_participants (user_id, state);
