-- V46 — Feature 027: ghim ghi chú lên đầu bảng tin hội thoại.
--
-- Cờ nằm trên chính hàng ghi chú chứ không dùng lại bảng `message_pins`: ghi chú
-- không phải tin nhắn, và ghim ghi chú không được kéo theo luật ghim tin (giới
-- hạn số tin ghim, log sự kiện ghim, tự bỏ ghim khi thu hồi).

ALTER TABLE notes ADD COLUMN pinned BOOLEAN NOT NULL DEFAULT FALSE;

-- Bảng tin đọc theo hội thoại: ghi chú đã ghim trước, còn lại mới nhất trước.
DROP INDEX IF EXISTS idx_notes_conversation_created;
CREATE INDEX idx_notes_conversation_pinned_created
    ON notes (conversation_id, pinned DESC, created_at DESC);
