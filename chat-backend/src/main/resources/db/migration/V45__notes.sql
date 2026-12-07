-- V45 — Feature 027: Ghi chú trong hội thoại (Bảng tin hội thoại)
--
-- Ghi chú là thực thể riêng, KHÔNG phải tin nhắn: sửa ghi chú không được đi qua
-- luật thu hồi / lịch sử chỉnh sửa / xoá lịch sử riêng của tin nhắn. Khi tạo thì
-- backend sinh thêm một tin nhắn content_type='system' để thành viên biết trong
-- khung chat, nhưng bản thân nội dung ghi chú sống ở bảng này.

CREATE TABLE notes (
    id               VARCHAR(64) PRIMARY KEY,
    conversation_id  VARCHAR(64) NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
    creator_id       VARCHAR(64) NOT NULL REFERENCES users(id),
    content          VARCHAR(2000) NOT NULL,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Bảng tin đọc theo hội thoại, mới nhất trước.
CREATE INDEX idx_notes_conversation_created ON notes (conversation_id, created_at DESC);
