-- V85 — Xác thực 2 lớp bằng mã TOTP (feature 043).
--
-- Bảng riêng thay vì thêm cột vào users: xoá được gọn nếu bỏ tính năng, và bảng
-- users (đọc ở mọi request) không phình thêm cột bí mật.
--
-- Secret luôn được mã hoá AES-GCM ở tầng ứng dụng trước khi ghi (cột *_encrypted).
-- pending_secret_encrypted: secret vừa sinh ở bước "Thiết lập", chưa có hiệu lực
-- tới khi người dùng nhập đúng một mã (enabled_at còn NULL).
-- last_used_step: bước thời gian (30 giây) của mã đã dùng gần nhất — chống dùng lại
-- cùng một mã trong cửa sổ hợp lệ.

CREATE TABLE user_two_factor (
    user_id                  VARCHAR(40)  PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    secret_encrypted         TEXT,
    pending_secret_encrypted TEXT,
    enabled_at               TIMESTAMPTZ,
    last_used_step           BIGINT,
    CONSTRAINT user_two_factor_enabled_has_secret
        CHECK (enabled_at IS NULL OR secret_encrypted IS NOT NULL)
);

-- Mã dự phòng dùng một lần khi mất điện thoại. Chỉ lưu SHA-256 của mã (mã ngẫu
-- nhiên đủ dài nên không cần hàm băm chậm).
CREATE TABLE user_recovery_codes (
    id         BIGSERIAL    PRIMARY KEY,
    user_id    VARCHAR(40)  NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    code_hash  VARCHAR(64)  NOT NULL,
    used_at    TIMESTAMPTZ
);

CREATE INDEX user_recovery_codes_user_idx ON user_recovery_codes (user_id);
