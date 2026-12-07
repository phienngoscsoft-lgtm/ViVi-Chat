-- V73 — Index theo rà soát DB 2026-09-26: thêm chỗ thiếu, bỏ chỗ trùng.
--
-- Không dùng CONCURRENTLY: Flyway chạy migration trong transaction, và index trên
-- bảng partition (messages) không hỗ trợ CONCURRENTLY. Các bảng còn lại nhỏ; riêng
-- partial index trên messages đo trên DB dev 3 triệu tin dựng mất ~0,3s (khoá ghi
-- messages trong khoảng đó).

-- 1. Job dọn tin (MessageGcJob) tìm tin xoá mềm quá hạn (để xoá cứng) và tin thu hồi
--    quá hạn còn giữ tham chiếu tệp (để xoá tệp; dòng "đã thu hồi" thì giữ lại, và
--    metadata về NULL ngay sau đó nên tin rời khỏi index). deleted_at và recalled_at
--    không có index nên mỗi đêm quét tuần tự mọi partition cũ hơn 30 ngày, và chậm
--    dần theo tuổi hệ thống: 157ms trên 3 triệu tin → 0,07ms với index này. Partial
--    nên chỉ chứa đúng các tin job còn phải xử lý — tin sống không tốn gì. Cột
--    (created_at, id) khớp thứ tự con trỏ phân lô của job.
CREATE INDEX idx_messages_gc_candidates ON messages (created_at, id)
    WHERE deleted_at IS NOT NULL OR (recalled_at IS NOT NULL AND metadata IS NOT NULL);

-- 2. MessagePurgeService xoá dữ liệu con theo message_id cho TỪNG tin bị xoá cứng.
--    Khoá chính của bookmark / ẩn-tin bắt đầu bằng user_id nên không dùng được cho
--    phép tra này; message_pin_events thì không có index nào — mỗi tin bị xoá là một
--    lượt quét trọn cả ba bảng.
CREATE INDEX idx_message_bookmarks_message ON message_bookmarks (message_id);
CREATE INDEX idx_user_message_hidden_message ON user_message_hidden (message_id);
CREATE INDEX idx_message_pin_events_message ON message_pin_events (message_id);

-- 3. Bảng tin hội thoại liệt kê bình chọn / nhắc hẹn theo hội thoại, và xoá hội thoại
--    kéo theo ON DELETE CASCADE sang hai bảng này — cả hai đều đang quét tuần tự.
CREATE INDEX idx_polls_conversation_created ON polls (conversation_id, created_at DESC);
CREATE INDEX idx_appointments_conversation_time ON appointments (conversation_id, appointment_time);

-- 4. Index trùng: mỗi cái đều có index khác phục vụ y hệt, chỉ còn là chi phí ghi.
DROP INDEX IF EXISTS idx_message_reactions_message;      -- = tiền tố PK (message_id, user_id)
DROP INDEX IF EXISTS idx_room_blocked_users_room;        -- = tiền tố PK (conversation_id, user_id)
DROP INDEX IF EXISTS idx_members_user;                   -- = tiền tố idx_conv_members_user_pinned (user_id, pinned_at)
DROP INDEX IF EXISTS idx_app_releases_platform_version;  -- = unique (platform, version_code), btree đọc ngược được
