-- V67 — Mốc thời gian vô hiệu hoá mọi access token đã phát trước đó.
--
-- Trước migration này, "đặt lại mật khẩu hộ" chỉ xoá refresh token. Access token
-- là JWT tự chứng thực nên thiết bị đang mở app vẫn gọi API bình thường tới hết
-- APP_JWT_TTL_MINUTES (cấu hình thật: 7 ngày) — đúng thứ mà hộp thoại của admin
-- hứa là "mọi thiết bị bị đăng xuất" nhưng không làm được.
--
-- Mốc này cho phép kiểm tra rẻ ở tầng filter: token nào có `iat` trước mốc thì
-- coi như đã bị thu hồi. Cùng cơ chế cache với cờ khoá tài khoản (V62).

ALTER TABLE users ADD COLUMN IF NOT EXISTS sessions_valid_from timestamptz;

COMMENT ON COLUMN users.sessions_valid_from IS
    'NULL = chưa thu hồi phiên nào. Khác NULL = mọi access token phát trước mốc này bị từ chối (403 SESSION_REVOKED).';
