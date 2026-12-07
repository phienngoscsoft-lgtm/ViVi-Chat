-- V66 — Ghi nhớ máy đang chạy bản app nào.
--
-- Không có cột này thì push "đã có bản mới" phải bắn cho toàn bộ thiết bị của nền
-- tảng đó, kể cả máy vừa cập nhật xong — người chăm cập nhật nhất lại bị làm phiền
-- nhiều nhất, và đó là cách nhanh nhất để họ tắt thông báo của app.
--
-- NULL = máy đang chạy bản app cũ hơn tính năng này (chưa gửi versionCode lên khi
-- đăng ký token). Coi như đã cũ: đó chính xác là điều ta biết về nó.

ALTER TABLE device_tokens ADD COLUMN IF NOT EXISTS app_version integer;

COMMENT ON COLUMN device_tokens.app_version IS
    'versionCode của bản app trên máy này (phần sau dấu + trong pubspec). NULL = bản cũ chưa báo, coi như đã lạc hậu.';

-- Truy vấn duy nhất dùng tới cột này: "máy nào của nền tảng X đang chạy bản cũ hơn N".
CREATE INDEX IF NOT EXISTS idx_device_tokens_platform_app_version
    ON device_tokens (platform, app_version);
