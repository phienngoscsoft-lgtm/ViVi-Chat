-- V25 — Feature: Messages Metadata JSONB Refactoring
-- Gộp tất cả các cột nullable của các loại tin nhắn đặc thù vào 1 cột JSONB.

-- 1. Thêm cột metadata
ALTER TABLE messages ADD COLUMN metadata JSONB;

-- 2. Di chuyển dữ liệu cũ sang cột metadata
UPDATE messages
SET metadata = jsonb_strip_nulls(jsonb_build_object(
    'attachment_url', attachment_url,
    'attachment_mime', attachment_mime,
    'attachment_size', attachment_size,
    'attachment_name', attachment_name,
    'attachment_width', attachment_width,
    'attachment_height', attachment_height,
    'attachment_duration_ms', attachment_duration_ms,
    'sticker_id', sticker_id,
    'contact_user_id', contact_user_id,
    'contact_username', contact_username,
    'contact_display_name', contact_display_name,
    'contact_avatar_url', contact_avatar_url,
    'link_title', link_title,
    'link_description', link_description,
    'link_image_url', link_image_url,
    'link_site_name', link_site_name,
    'appointment_id', appointment_id
));

-- 3. Xoá index cũ của attachment_name
DROP INDEX IF EXISTS idx_messages_attachment_name_trgm;

-- 4. Xoá các cột cũ
ALTER TABLE messages
    DROP COLUMN IF EXISTS attachment_url,
    DROP COLUMN IF EXISTS attachment_mime,
    DROP COLUMN IF EXISTS attachment_size,
    DROP COLUMN IF EXISTS attachment_name,
    DROP COLUMN IF EXISTS attachment_width,
    DROP COLUMN IF EXISTS attachment_height,
    DROP COLUMN IF EXISTS attachment_duration_ms,
    DROP COLUMN IF EXISTS sticker_id,
    DROP COLUMN IF EXISTS contact_user_id,
    DROP COLUMN IF EXISTS contact_username,
    DROP COLUMN IF EXISTS contact_display_name,
    DROP COLUMN IF EXISTS contact_avatar_url,
    DROP COLUMN IF EXISTS link_title,
    DROP COLUMN IF EXISTS link_description,
    DROP COLUMN IF EXISTS link_image_url,
    DROP COLUMN IF EXISTS link_site_name,
    DROP COLUMN IF EXISTS appointment_id;

-- 5. Tạo index GIN Trigram trên metadata->>'attachment_name' để tối ưu LIKE tìm kiếm
CREATE INDEX IF NOT EXISTS idx_messages_attachment_name_trgm ON messages USING gin (lower(metadata->>'attachment_name') gin_trgm_ops);
