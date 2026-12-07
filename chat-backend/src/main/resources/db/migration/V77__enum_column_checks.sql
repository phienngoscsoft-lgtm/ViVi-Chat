-- V77 — CHECK cho các cột kiểu enum còn thiếu (rà soát DB 2026-09-26).
--
-- Các cột dưới đây trước chỉ được kiểm ở tầng ứng dụng. Một lối ghi mới quên kiểm, hoặc
-- SQL tay lúc vận hành, là lọt giá trị lạ vào DB, và mọi nhánh so khớp theo chuỗi âm thầm
-- bỏ qua dòng đó. Danh sách giá trị lấy từ hằng số trong code — thêm giá trị ở code thì
-- phải thêm migration nới CHECK tương ứng:
--   conversation_members.role        ConversationMemberEntity.ROLE_*
--   messages.content_type            MessageContentType
--   appointments.status / repeat_type AppointmentService
--   outbox_events.status             OutboxEventStore, OutboxEventScheduler
--   background_tasks.status          BackgroundTaskService, BackgroundTaskScheduler
--   device_tokens.platform           DeviceTokenController (chỉ app di động đăng ký push)
--   meeting_participants.status      MeetingService
--   tasks.status                     TaskService
--
-- Dữ liệu đã lỡ lệch thì dừng và nêu đích danh, cùng cách V70 — migration không tự đoán
-- giá trị đúng. messages phải quét cả bảng khi thêm CHECK: đo trên DB dev 3 triệu tin
-- mất ~0,9s, khoá bảng trong lúc đó (chạy lúc khởi động, chưa nhận request).

CREATE FUNCTION pg_temp.v77_add_enum_check(tbl text, col text, allowed text[]) RETURNS void AS $$
DECLARE
    unexpected text;
BEGIN
    EXECUTE format('SELECT string_agg(DISTINCT %1$I::text, '', '') FROM %2$I WHERE NOT (%1$I = ANY ($1))',
                   col, tbl)
        INTO unexpected USING allowed;
    IF unexpected IS NOT NULL THEN
        RAISE EXCEPTION 'V77: %.% có giá trị ngoài danh sách cho phép (%): %. '
            'Sửa dữ liệu rồi chạy lại migration.', tbl, col, array_to_string(allowed, ', '), unexpected;
    END IF;
    EXECUTE format('ALTER TABLE %I ADD CONSTRAINT %I CHECK (%I = ANY (%L::text[]))',
                   tbl, tbl || '_' || col || '_check', col, allowed);
END
$$ LANGUAGE plpgsql;

SELECT pg_temp.v77_add_enum_check('conversation_members', 'role', ARRAY['admin', 'member']);
SELECT pg_temp.v77_add_enum_check('messages', 'content_type', ARRAY[
    'text', 'image', 'video', 'file', 'audio', 'sticker', 'contact', 'location',
    'system', 'appointment', 'poll', 'call']);
SELECT pg_temp.v77_add_enum_check('appointments', 'status', ARRAY['active', 'completed', 'cancelled']);
SELECT pg_temp.v77_add_enum_check('appointments', 'repeat_type', ARRAY['none', 'daily', 'weekly', 'monthly']);
SELECT pg_temp.v77_add_enum_check('outbox_events', 'status',
    ARRAY['PENDING', 'PROCESSING', 'PROCESSED', 'FAILED', 'DEAD_LETTER']);
SELECT pg_temp.v77_add_enum_check('background_tasks', 'status',
    ARRAY['PENDING', 'RUNNING', 'PROCESSED', 'FAILED', 'DEAD_LETTER']);
SELECT pg_temp.v77_add_enum_check('device_tokens', 'platform', ARRAY['android', 'ios']);
SELECT pg_temp.v77_add_enum_check('meeting_participants', 'status', ARRAY['pending', 'accepted', 'declined']);
SELECT pg_temp.v77_add_enum_check('tasks', 'status', ARRAY['todo', 'in_progress', 'done']);

DROP FUNCTION pg_temp.v77_add_enum_check(text, text, text[]);
