-- Kích hoạt extension pg_trgm cho substring/regex index matching
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- Tạo GIN Index cho cột text của messages để tối ưu hóa LIKE %keyword% (đã qua lower)
CREATE INDEX IF NOT EXISTS idx_messages_text_trgm ON messages USING gin (lower(text) gin_trgm_ops);

-- Tạo GIN Index cho cột attachment_name của messages để tối ưu hóa LIKE %keyword% (đã qua lower)
CREATE INDEX IF NOT EXISTS idx_messages_attachment_name_trgm ON messages USING gin (lower(attachment_name) gin_trgm_ops);

-- Tạo GIN Index cho cột display_name của users để tối ưu hóa LIKE %keyword% (đã qua lower)
CREATE INDEX IF NOT EXISTS idx_users_display_name_trgm ON users USING gin (lower(display_name) gin_trgm_ops);
