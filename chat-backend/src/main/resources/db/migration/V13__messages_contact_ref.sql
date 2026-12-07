-- V13 — Feature 012 — Contact Card
-- Thêm 4 cột snapshot cho tin contact. Soft FK (KHÔNG constraint cứng tới
-- users.id) để cho phép user bị xoá mà tin contact cũ vẫn render snapshot info.
-- Đồng nhất pattern attachment_* (008) và sticker_id (011).

ALTER TABLE messages
    ADD COLUMN contact_user_id VARCHAR(40),
    ADD COLUMN contact_username VARCHAR(120),
    ADD COLUMN contact_display_name VARCHAR(255),
    ADD COLUMN contact_avatar_url VARCHAR(500);
