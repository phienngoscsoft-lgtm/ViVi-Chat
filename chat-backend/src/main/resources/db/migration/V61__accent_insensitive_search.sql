-- V61 — Tìm kiếm bỏ dấu (accent-insensitive) cho người dùng, nhóm và tin nhắn.
--
-- Gõ "duc" phải ra "Đức", và gõ "Đức" cũng phải ra "duc". Việc chuẩn hoá được đẩy
-- xuống DB thay vì làm ở Java để CẢ HAI vế của phép so sánh đi qua CÙNG một hàm:
-- nếu Java và Postgres bỏ dấu lệch nhau dù chỉ một ký tự (vd 'ß' → 'ss' ở Postgres
-- nhưng giữ nguyên ở Java NFD) thì kết quả sẽ hụt âm thầm, không ai phát hiện ra.

CREATE EXTENSION IF NOT EXISTS unaccent;

-- unaccent() chỉ được đánh dấu STABLE (dictionary có thể được nạp lại lúc runtime)
-- nên Postgres từ chối dùng nó trực tiếp trong index expression. Bọc lại thành
-- IMMUTABLE, và chỉ định dictionary tường minh ('unaccent') để kết quả không phụ
-- thuộc search_path của session — nếu không, index và truy vấn có thể chuẩn hoá
-- khác nhau và index trả kết quả sai.
CREATE OR REPLACE FUNCTION search_normalize(text)
    RETURNS text
    LANGUAGE sql
    IMMUTABLE
    PARALLEL SAFE
    STRICT
AS $$ SELECT lower(unaccent('unaccent', $1)) $$;

-- Index mới trên biểu thức đã chuẩn hoá. Các index cũ trên lower(col) trở nên vô
-- dụng ngay khi mệnh đề WHERE đổi sang search_normalize(col) — giữ lại chỉ tốn
-- thêm chi phí ghi mỗi lần INSERT/UPDATE nên drop ở cuối file.
--
-- CẢNH BÁO VẬN HÀNH: hai index trên `messages` được xây trên bảng partitioned,
-- nghĩa là mọi partition đều bị quét và KHOÁ GHI cho tới khi xong. Chạy migration
-- này vào giờ thấp điểm; ước lượng trước bằng
--   SELECT pg_size_pretty(pg_total_relation_size('messages'));
CREATE INDEX IF NOT EXISTS idx_users_display_name_norm_trgm
    ON users USING gin (search_normalize(display_name) gin_trgm_ops);

CREATE INDEX IF NOT EXISTS idx_user_nicknames_norm_trgm
    ON user_nicknames USING gin (search_normalize(nickname) gin_trgm_ops);

CREATE INDEX IF NOT EXISTS idx_conversations_name_norm_trgm
    ON conversations USING gin (search_normalize(name) gin_trgm_ops);

CREATE INDEX IF NOT EXISTS idx_messages_text_norm_trgm
    ON messages USING gin (search_normalize(text) gin_trgm_ops);

CREATE INDEX IF NOT EXISTS idx_messages_attachment_name_norm_trgm
    ON messages USING gin (search_normalize(metadata->>'attachment_name') gin_trgm_ops);

DROP INDEX IF EXISTS idx_users_display_name_trgm;
DROP INDEX IF EXISTS idx_messages_text_trgm;
DROP INDEX IF EXISTS idx_messages_attachment_name_trgm;
