-- Feature 014 — Group Chat metadata.
-- Mở rộng bảng `conversations` để hỗ trợ nhóm chat (type='room').
-- LƯU Ý: cột `name` và `created_by` đã tồn tại từ V1; ở đây chỉ thêm:
--   - avatar_url:     URL avatar nhóm (phase 1 chưa upload thực, để dành cho feature sau)
--   - client_room_id: idempotency key do client gửi khi tạo nhóm (chống tạo trùng do retry)
--   - deleted_at:     soft-delete timestamp (admin xoá nhóm; nhóm ẩn khỏi list nhưng giữ lịch sử)
-- LƯU Ý: V1 đã có `conversation_members.role` + `joined_at` mặc định 'member'/now() —
--   feature 014 reuse trực tiếp, KHÔNG cần migration V18 riêng cho role.

ALTER TABLE conversations
    ADD COLUMN avatar_url     varchar(512) NULL,
    ADD COLUMN client_room_id varchar(64)  NULL,
    ADD COLUMN deleted_at     timestamptz  NULL;

-- Partial unique index cho idempotent createRoom
CREATE UNIQUE INDEX idx_conversations_client_room_id
    ON conversations(client_room_id)
    WHERE client_room_id IS NOT NULL;

-- Index hỗ trợ list-conversations loại bỏ ROOM soft-deleted nhanh
CREATE INDEX idx_conversations_active
    ON conversations(id)
    WHERE deleted_at IS NULL;

-- Index hỗ trợ "thành viên cũ nhất chưa-phải-admin" cho auto-promote khi admin cuối rời
CREATE INDEX idx_conv_members_room_joined
    ON conversation_members(conversation_id, joined_at ASC)
    WHERE role = 'member';

COMMENT ON COLUMN conversations.avatar_url     IS 'URL avatar nhóm (ROOM only); phase 1 chưa upload thực, dùng placeholder ở client';
COMMENT ON COLUMN conversations.client_room_id IS 'Idempotency key client gửi khi createRoom; partial unique';
COMMENT ON COLUMN conversations.deleted_at     IS 'Soft-delete timestamp; NULL = đang hoạt động';
