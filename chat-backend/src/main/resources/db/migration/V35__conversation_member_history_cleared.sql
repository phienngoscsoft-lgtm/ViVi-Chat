-- V35 — Xóa lịch sử trò chuyện (per-user), tham chiếu tính năng "Delete chat
-- history" của Zalo. Mỗi user tự xóa lịch sử một hội thoại CHỈ Ở PHÍA MÌNH:
-- đối phương không bị ảnh hưởng, tin nhắn KHÔNG bị xóa vật lý (bảng messages
-- đang partition theo created_at, xóa cứng rất tốn kém và không thể per-user).
--
-- Thay vào đó lưu một MỐC THỜI GIAN per-user-per-conversation: mọi tin nhắn có
-- created_at <= history_cleared_at sẽ bị ẩn khỏi lịch sử của riêng user này.
-- Tin nhắn mới sau thời điểm clear vẫn hiển thị bình thường (đúng hành vi Zalo).
--
-- Lưu trên conversation_members (cầu nối N-N user↔conversation) cùng chỗ với
-- pinned_at / muted_until (V14) — tận dụng PK (conversation_id, user_id), không
-- cần bảng mới, áp dụng đồng nhất cho cả DM lẫn room.
--
-- history_cleared_at TIMESTAMPTZ: NULL = chưa từng xóa (hiện toàn bộ lịch sử);
--   timestamp = thời điểm xóa gần nhất, chỉ hiện tin created_at > mốc này.

ALTER TABLE conversation_members
    ADD COLUMN history_cleared_at TIMESTAMPTZ NULL;
