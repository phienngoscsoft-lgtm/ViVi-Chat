-- V36 — Denormalize mốc thời gian đã-đọc (DB-01).
--
-- Trước đây unread count trong danh sách hội thoại (ConversationSummaryRepository)
-- so sánh created_at của tin nhắn với created_at của last_read_message_id thông
-- qua một subquery tra cứu messages CHỈ theo id:
--     (select r.created_at from messages r where r.id = me.last_read_message_id)
-- Bảng messages đã partition theo created_at (V27) → lookup theo-id KHÔNG prune
-- được partition, buộc probe mọi partition, chạy correlated cho tới 200 hội thoại
-- ở đúng luồng nóng nhất (list hội thoại + unread-sync).
--
-- Khắc phục: denormalize last_read_at (timestamptz) vào conversation_members.
-- Query unread chỉ còn so sánh m.created_at > me.last_read_at → predicate trên
-- khóa phân vùng, prune partition + dùng index (conversation_id, created_at DESC).
-- Ghi cùng chỗ với last_read_message_id ở đường markAsRead / markAllAsRead.

ALTER TABLE conversation_members
    ADD COLUMN last_read_at TIMESTAMPTZ NULL;

-- Backfill từ last_read_message_id hiện có. Một lần duy nhất khi migrate; quét
-- mọi partition ở đây chấp nhận được vì không nằm trên luồng nóng runtime.
UPDATE conversation_members cm
SET last_read_at = m.created_at
FROM messages m
WHERE m.id = cm.last_read_message_id
  AND cm.last_read_message_id IS NOT NULL;
