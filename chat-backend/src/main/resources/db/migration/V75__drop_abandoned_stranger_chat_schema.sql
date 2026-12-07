-- V75 — Gỡ phần schema còn sót của tính năng "tin nhắn từ người lạ" (V19).
--
-- V19 và toàn bộ logic của tính năng (kết bạn / chặn, hàng chờ duyệt tin người lạ,
-- cài đặt nhận tin người lạ) vào cùng commit 4ce01fd ngày 2026-06-02. Chưa đầy hai tiếng
-- sau, commit a182004 gỡ hết logic, nhưng schema thì ở lại vì migration đã chạy không sửa
-- được. Rà soát DB 2026-09-26 xác nhận không code nào còn đọc/ghi:
--   * relationships                                — rỗng;
--   * conversation_members.stranger_status          — luôn 'active';
--   * users.privacy_allow_stranger_chat             — luôn true, không màn hình nào đổi.
-- DROP COLUMN chỉ sửa catalog nên khoá bảng rất ngắn.
--
-- Muốn làm lại tính năng này thì thiết kế lại bằng migration mới, theo spec mới.

-- "Không mất dữ liệu" mới chỉ kiểm được trên DB dev. Từ a182004 không code nào ghi giá
-- trị khác mặc định, nên chỉ DB từng chạy các bản 4ce01fd…c27609b (09:11–10:55 ngày
-- 2026-06-02) và có người dùng tính năng mới có thể có. Gặp DB như vậy thì dừng để người
-- vận hành tự xem, không lặng lẽ xoá. Kiểm bằng SQL động vì chạy lại migration trên DB
-- đã xoá thì bảng / cột không còn.
DO $$
DECLARE
    relationship_rows bigint := 0;
    pending_members bigint := 0;
    opted_out_users bigint := 0;
BEGIN
    IF to_regclass('relationships') IS NOT NULL THEN
        EXECUTE 'SELECT count(*) FROM relationships' INTO relationship_rows;
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema = current_schema()
                 AND table_name = 'conversation_members' AND column_name = 'stranger_status') THEN
        EXECUTE 'SELECT count(*) FROM conversation_members WHERE stranger_status <> ''active'''
            INTO pending_members;
    END IF;
    IF EXISTS (SELECT 1 FROM information_schema.columns
               WHERE table_schema = current_schema()
                 AND table_name = 'users' AND column_name = 'privacy_allow_stranger_chat') THEN
        EXECUTE 'SELECT count(*) FROM users WHERE NOT privacy_allow_stranger_chat'
            INTO opted_out_users;
    END IF;

    IF relationship_rows + pending_members + opted_out_users > 0 THEN
        RAISE EXCEPTION 'V75: còn dữ liệu của tính năng tin nhắn người lạ (relationships: %, '
            'thành viên chờ duyệt: %, người dùng tắt nhận tin người lạ: %). Xem và tự xoá '
            'rồi chạy lại migration.', relationship_rows, pending_members, opted_out_users;
    END IF;
END $$;

DROP TABLE IF EXISTS relationships;

-- CHECK conversation_members_stranger_status_check đi theo cột.
ALTER TABLE conversation_members DROP COLUMN IF EXISTS stranger_status;

ALTER TABLE users DROP COLUMN IF EXISTS privacy_allow_stranger_chat;
