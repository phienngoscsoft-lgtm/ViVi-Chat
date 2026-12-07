-- V70 — Username duy nhất KHÔNG phân biệt hoa thường, giữ ở tầng DB.
--
-- Trước bản này chỉ có UNIQUE(username) — phân biệt hoa thường — còn "không phân
-- biệt" chỉ là bước kiểm tra ở ứng dụng (existsByUsernameIgnoreCase rồi mới chèn).
-- Hai lượt đăng ký "ABC" và "abc" tới cùng lúc lọt qua cả hai; sau đó đăng nhập tra
-- lower(username) ra HAI dòng và ném lỗi, nên cả hai tài khoản đều không vào được
-- (rà soát DB 2026-09-26, P5 — tái hiện 20/20 lần).
--
-- Index cũ idx_users_username_lower (V1) không unique và đúng biểu thức này, nên
-- bị thay luôn: truy vấn đăng nhập vẫn dùng được index mới.

-- Dữ liệu đã lỡ trùng thì CREATE UNIQUE INDEX sẽ hỏng với thông báo khó hiểu. Dừng
-- sớm và chỉ đích danh để người vận hành tự quyết (đổi tên hoặc gộp tài khoản) —
-- migration không được tự ý đổi username vì người dùng đó sẽ không đăng nhập được.
DO $$
DECLARE
    duplicated text;
BEGIN
    SELECT string_agg(lower_name, ', ')
    INTO duplicated
    FROM (
        SELECT lower(username) AS lower_name
        FROM users
        GROUP BY lower(username)
        HAVING count(*) > 1
    ) d;

    IF duplicated IS NOT NULL THEN
        RAISE EXCEPTION 'V70: có username trùng khi bỏ qua hoa thường: %. '
            'Đổi tên hoặc gộp các tài khoản này rồi chạy lại migration.', duplicated;
    END IF;
END $$;

CREATE UNIQUE INDEX uq_users_username_lower ON users (lower(username));

DROP INDEX IF EXISTS idx_users_username_lower;
