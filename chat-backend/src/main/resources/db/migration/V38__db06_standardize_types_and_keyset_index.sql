-- V38 — DB-06: chuẩn hoá kiểu dữ liệu lệch chuẩn + index hỗ trợ keyset pagination.
--
-- Ba việc:
--   1. device_tokens.last_seen_at: TIMESTAMP (không timezone) -> TIMESTAMPTZ như mọi bảng khác.
--      App ghi Instant với hibernate.jdbc.time_zone=UTC nên giá trị naive đang lưu là giờ UTC;
--      diễn giải 'AT TIME ZONE UTC' cho kết quả timestamptz đúng thời điểm gốc.
--   2. Chuẩn hoá độ dài id về VARCHAR(40) (bằng users.id/conversations.id) cho các cột đang
--      lệch: appointments.* (đang 64) và device_tokens.user_id (đang 128). Id là ULID 26 ký tự
--      nên thu ngắn không mất dữ liệu.
--   3. Thêm cột tie-break id DESC vào index keyset của messages. Query lịch sử
--      (MessageRepositoryImpl.jdbcFindHistoryBefore) sort ORDER BY created_at DESC, id DESC và
--      lọc deleted_at IS NULL; index cũ thiếu id nên phần tie-break phải sort trong bộ nhớ.

-- 1. device_tokens.last_seen_at -> timestamptz
ALTER TABLE device_tokens
    ALTER COLUMN last_seen_at TYPE TIMESTAMPTZ
    USING last_seen_at AT TIME ZONE 'UTC';

-- 2. Chuẩn hoá độ dài id = 40 (đổi cột con trước, cột được tham chiếu sau)
ALTER TABLE appointment_assignees
    ALTER COLUMN appointment_id TYPE VARCHAR(40),
    ALTER COLUMN user_id        TYPE VARCHAR(40);

ALTER TABLE appointments
    ALTER COLUMN id              TYPE VARCHAR(40),
    ALTER COLUMN conversation_id TYPE VARCHAR(40),
    ALTER COLUMN creator_id      TYPE VARCHAR(40);

ALTER TABLE device_tokens
    ALTER COLUMN user_id TYPE VARCHAR(40);

-- 3. Index keyset messages có tie-break id DESC.
--    Giữ dạng partial WHERE deleted_at IS NULL để trùng đúng điều kiện query lịch sử.
DROP INDEX IF EXISTS idx_messages_active;
CREATE INDEX idx_messages_active ON messages (conversation_id, created_at DESC, id DESC)
    WHERE deleted_at IS NULL;
