-- V82 — Ảnh bìa hồ sơ người dùng (hiện ở popup "Thông tin tài khoản", kiểu Zalo).
--
-- Cùng mô hình với avatar ở V18: `cover_base_key` là UUID định danh phiên bản hiện
-- hành (đổi ảnh → khoá mới → URL mới, khỏi lo cache), `cover_mime` để sinh đuôi tệp.
-- Cả hai NULL = chưa đặt ảnh bìa, client vẽ dải màu mặc định.
--
-- Ảnh bìa luôn được server mã hoá lại thành JPEG (ảnh chụp, không cần nền trong suốt)
-- nên chỉ chấp nhận đúng một MIME.

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS cover_base_key TEXT,
    ADD COLUMN IF NOT EXISTS cover_mime     TEXT;

ALTER TABLE users
    ADD CONSTRAINT users_cover_mime_check
        CHECK (cover_mime IS NULL OR cover_mime = 'image/jpeg');

ALTER TABLE users
    ADD CONSTRAINT users_cover_pair_check
        CHECK ((cover_base_key IS NULL AND cover_mime IS NULL)
               OR (cover_base_key IS NOT NULL AND cover_mime IS NOT NULL));

-- Phiên bản ảnh bìa cũ đi chung hàng chờ dọn với avatar (job AvatarGcJob), phân biệt
-- bằng scope — đường dẫn object và các cỡ ảnh khác avatar.
ALTER TABLE avatar_trash DROP CONSTRAINT avatar_trash_scope_check;
ALTER TABLE avatar_trash
    ADD CONSTRAINT avatar_trash_scope_check
        CHECK (scope IN ('user', 'room', 'cover'));
