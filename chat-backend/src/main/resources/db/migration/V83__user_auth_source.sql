-- V83 — Nguồn xác thực của tài khoản (feature 041: đăng nhập LDAP / Active Directory).
--
-- LOCAL: mật khẩu BCrypt trong users.password_hash (đăng ký, admin tạo, admin khởi tạo).
-- LDAP : mật khẩu thuộc danh bạ công ty; tài khoản tạo tự động ở lần đăng nhập đầu,
--        password_hash mang giá trị không phải BCrypt nên không bao giờ khớp.
--
-- Mọi tài khoản đã có trước migration này là LOCAL (giá trị mặc định).

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS auth_source VARCHAR(16) NOT NULL DEFAULT 'LOCAL';

ALTER TABLE users
    ADD CONSTRAINT users_auth_source_check
        CHECK (auth_source IN ('LOCAL', 'LDAP'));
