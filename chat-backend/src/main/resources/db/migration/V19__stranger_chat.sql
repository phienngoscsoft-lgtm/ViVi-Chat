-- Feature 019: Stranger Chat (Tin nhắn từ người lạ)

-- 1. Cài đặt riêng tư nhận tin nhắn người lạ cho user
ALTER TABLE users
    ADD COLUMN privacy_allow_stranger_chat BOOLEAN NOT NULL DEFAULT TRUE;

-- 2. Bảng quan hệ bạn bè & chặn
CREATE TABLE relationships (
    user_id     VARCHAR(40) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    peer_id     VARCHAR(40) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    status      VARCHAR(20) NOT NULL, -- 'friend', 'blocked'
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, peer_id),
    CONSTRAINT relationships_status_check CHECK (status IN ('friend', 'blocked'))
);

CREATE INDEX idx_relationships_peer_status ON relationships (peer_id, status);

-- 3. Trạng thái phê duyệt tin nhắn chờ cho thành viên hội thoại
ALTER TABLE conversation_members
    ADD COLUMN stranger_status VARCHAR(20) NOT NULL DEFAULT 'active';

ALTER TABLE conversation_members
    ADD CONSTRAINT conversation_members_stranger_status_check
        CHECK (stranger_status IN ('active', 'pending_approval'));
