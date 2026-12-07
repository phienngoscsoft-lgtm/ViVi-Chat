-- V15 — Feature 013 — Link aggregation cho panel "Thông tin hội thoại".
-- Phát hiện URL trong text tin nhắn tại write-time (DmService.sendDm) bằng
-- regex 'https?://...' rồi đánh cờ + lưu URL đầu tiên. Tin cũ trước V15 mặc
-- định has_url=false (KHÔNG backfill — FR-024 chỉ áp dụng cho tin mới).
--
-- has_url BOOLEAN NOT NULL DEFAULT FALSE: cờ "tin có chứa ít nhất 1 URL".
-- first_url TEXT NULL: URL đầu tiên trích từ text. NULL khi has_url=false.
--
-- Partial index `WHERE has_url = TRUE`: chỉ index tin có URL (giả định ~10-20%
-- tổng tin) → tiết kiệm dung lượng, query LinkSection rất nhanh:
--   SELECT ... FROM messages
--   WHERE conversation_id=? AND has_url=true AND recalled_at IS NULL
--   ORDER BY created_at DESC LIMIT 5

ALTER TABLE messages
    ADD COLUMN has_url   BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN first_url TEXT    NULL;

CREATE INDEX idx_messages_conv_has_url_created
    ON messages (conversation_id, created_at DESC)
    WHERE has_url = TRUE;
