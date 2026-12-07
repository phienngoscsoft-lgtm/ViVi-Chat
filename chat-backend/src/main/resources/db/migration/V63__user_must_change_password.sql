-- V63 — Cờ buộc đổi mật khẩu ở lần đăng nhập kế tiếp.
--
-- Khi admin đặt lại mật khẩu hộ (nhân viên quên mật khẩu), mật khẩu đó là thứ
-- admin biết. Nó chỉ được phép sống đúng một lần đăng nhập: người dùng vào tới
-- màn đổi mật khẩu rồi bị chặn ở đó cho tới khi đặt mật khẩu riêng.

ALTER TABLE users ADD COLUMN IF NOT EXISTS must_change_password boolean NOT NULL DEFAULT false;

COMMENT ON COLUMN users.must_change_password IS
    'true = mật khẩu hiện tại do admin đặt hộ; chặn mọi API trừ đổi mật khẩu cho tới khi người dùng tự đặt lại.';
