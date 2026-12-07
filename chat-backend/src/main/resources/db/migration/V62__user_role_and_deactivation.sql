-- V62 — Quyền quản trị thành dữ liệu, và vô hiệu hoá tài khoản thành trạng thái.
--
-- Trước migration này quyền admin được suy ra từ `username = 'admin'` (hard-code ở
-- cả backend lẫn frontend) nên hệ thống chỉ có đúng một admin và không đổi tên
-- được tài khoản đó. Việc vô hiệu hoá thì được mã hoá vào chính displayName
-- (tiền tố "[Đã khóa] ") cộng với ghi đè password bằng UUID ngẫu nhiên — một
-- chiều, không mở khoá lại được, và làm bẩn tên hiển thị ở mọi nơi trong app.
--
-- Cả hai giờ thành cột thật: `role` và `deactivated_at`.

ALTER TABLE users ADD COLUMN IF NOT EXISTS role varchar(16) NOT NULL DEFAULT 'USER';
ALTER TABLE users ADD COLUMN IF NOT EXISTS deactivated_at timestamptz;

ALTER TABLE users DROP CONSTRAINT IF EXISTS users_role_check;
ALTER TABLE users ADD CONSTRAINT users_role_check CHECK (role IN ('USER', 'ADMIN'));

COMMENT ON COLUMN users.role IS 'USER | ADMIN. ADMIN được gọi các endpoint quản trị dưới /api/users.';
COMMENT ON COLUMN users.deactivated_at IS 'NULL = đang hoạt động. Khác NULL = bị admin khoá, không đăng nhập được.';

-- Tài khoản admin hệ thống đang chạy phải giữ nguyên quyền sau khi đổi cách kiểm tra.
UPDATE users SET role = 'ADMIN' WHERE lower(username) = 'admin';

-- Di trú các tài khoản đã bị khoá theo cách cũ: đánh dấu bằng cột thật rồi trả
-- lại tên hiển thị sạch. Không khôi phục được password gốc (đã bị ghi đè ngẫu
-- nhiên) nên admin phải đặt lại mật khẩu khi mở khoá những tài khoản này.
UPDATE users
SET deactivated_at = COALESCE(updated_at, now()),
    display_name = substring(display_name from length('[Đã khóa] ') + 1)
WHERE display_name LIKE '[Đã khóa] %';

-- Danh sách quản trị lọc theo trạng thái rồi sắp theo username; index phủ đúng
-- nhánh "chỉ xem tài khoản đang hoạt động" là nhánh mặc định của màn hình.
CREATE INDEX IF NOT EXISTS idx_users_active_username
    ON users (username) WHERE deactivated_at IS NULL;
