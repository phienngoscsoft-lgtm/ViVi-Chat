-- V68 — Lý do của lần thu hồi phiên gần nhất, đi kèm mốc sessions_valid_from (V67).
--
-- V67 chỉ biết "token cũ đã chết" nên thiết bị bị đăng xuất chỉ nói được một câu
-- chung chung. Lưu lý do để máy đó báo đúng chuyện đã xảy ra: chính chủ vừa đổi
-- mật khẩu (nếu không phải họ thì là dấu hiệu bị chiếm tài khoản), hay quản trị
-- viên đặt lại mật khẩu (chỉ cần đăng nhập lại bằng mật khẩu mới).
--
-- Không đặt CHECK: tập giá trị do enum SessionRevocationReason quản lý, thêm lý
-- do mới không phải viết migration.

ALTER TABLE users ADD COLUMN IF NOT EXISTS sessions_revoked_reason varchar(32);

COMMENT ON COLUMN users.sessions_revoked_reason IS
    'Lý do của lần thu hồi phiên gần nhất (PASSWORD_CHANGED | PASSWORD_RESET | ACCOUNT_DEACTIVATED). NULL = chưa thu hồi, hoặc thu hồi trước V68.';
