-- V79 — Mỗi phiên đăng nhập có mã phiên riêng, để đá được TỪNG thiết bị.
--
-- Giới hạn "tối đa N thiết bị" trước đây chỉ xoá refresh token của máy cũ nhất. Access
-- token là JWT tự chứng thực (cấu hình thật sống 7 ngày) nên máy bị đẩy vẫn gọi API và
-- nhận realtime như chưa có gì — giới hạn tồn tại trên giấy. Giờ JWT mang mã phiên
-- (claim `sid`), filter tra mã đó ở mỗi request.
--
-- Mã phiên đứng yên qua các lượt xoay vòng refresh token (token_hash đổi, session_id
-- giữ nguyên), nên từ đây created_at là lúc BẮT ĐẦU phiên — máy bị đẩy ra là máy đăng
-- nhập lâu nhất.
--
-- Phiên bị đá không bị xoá mà đánh dấu revoked_at / revoked_reason: máy đó cần biết
-- VÌ SAO nó bị đăng xuất. Dòng này tự được GC dọn khi expires_at trôi qua (dài hơn
-- TTL access token nên lời giải thích luôn còn khi máy kia quay lại).

ALTER TABLE refresh_tokens ADD COLUMN IF NOT EXISTS session_id varchar(36);
-- Phiên đang có mỗi dòng một mã mới: không ai bị đăng xuất lúc deploy. Access token
-- phát trước bản này không có `sid` nên không bị kiểm, tự hết hạn theo TTL.
UPDATE refresh_tokens SET session_id = gen_random_uuid()::text WHERE session_id IS NULL;
ALTER TABLE refresh_tokens ALTER COLUMN session_id SET NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_refresh_tokens_session_id ON refresh_tokens (session_id);

ALTER TABLE refresh_tokens ADD COLUMN IF NOT EXISTS revoked_at timestamptz;
ALTER TABLE refresh_tokens ADD COLUMN IF NOT EXISTS revoked_reason varchar(32);

COMMENT ON COLUMN refresh_tokens.session_id IS
    'Mã phiên đăng nhập, trùng claim sid trong access token. Không đổi khi xoay vòng refresh token.';
COMMENT ON COLUMN refresh_tokens.created_at IS
    'Lúc bắt đầu phiên (đăng nhập). Từ V79 không đổi khi xoay vòng refresh token.';
COMMENT ON COLUMN refresh_tokens.revoked_at IS
    'Khác NULL = phiên đã bị đá (vd vượt giới hạn thiết bị); access token mang sid này nhận 403 SESSION_REVOKED.';
COMMENT ON COLUMN refresh_tokens.revoked_reason IS
    'Lý do đá phiên (SessionRevocationReason, vd DEVICE_LIMIT_REACHED). Không đặt CHECK — enum quản lý tập giá trị.';

-- Máy nhận push gắn với phiên đã đăng ký nó: phiên bị đá thì máy đó thôi nhận nội dung
-- tin nhắn trên màn khoá. NULL = đăng ký từ trước V79, app tự đăng ký lại mỗi lần mở.
ALTER TABLE device_tokens ADD COLUMN IF NOT EXISTS session_id varchar(36);
CREATE INDEX IF NOT EXISTS idx_device_tokens_session_id
    ON device_tokens (session_id) WHERE session_id IS NOT NULL;
