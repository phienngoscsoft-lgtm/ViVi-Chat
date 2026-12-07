-- V64 — Vá search_normalize để bản dump khôi phục được.
--
-- V61 định nghĩa hàm là `lower(unaccent('unaccent', $1))`. Tên `unaccent` trần chỉ tra
-- được qua search_path — mà pg_dump cố tình đặt `search_path = ''` trong file dump để
-- chống chiếm quyền qua schema giả. Hậu quả: khi khôi phục, tới lệnh CREATE INDEX dùng
-- search_normalize thì Postgres không tra ra hàm và DỪNG:
--
--   ERROR: function unaccent(unknown, text) does not exist
--   CONTEXT: SQL function "search_normalize" during inlining
--
-- Dữ liệu đã đổ xong trước đó nên nhìn qua tưởng chỉ là cảnh báo, nhưng mọi index và
-- ràng buộc tạo SAU điểm dừng đều không được tạo. Nói cách khác: trước bản vá này, bản
-- backup không khôi phục được trọn vẹn — phát hiện ra khi chạy scripts/restore-prod.sh.
--
-- Cách sửa là ghi rõ schema cho cả tên hàm lẫn tên dictionary. Không dùng
-- `SET search_path` trên hàm: làm vậy Postgres sẽ không inline được nữa và các index
-- GIN trên biểu thức mất tác dụng.
--
-- Kết quả trả về không đổi một ký tự nào, nên các index hiện có vẫn đúng và KHÔNG cần
-- xây lại.
CREATE OR REPLACE FUNCTION search_normalize(text)
    RETURNS text
    LANGUAGE sql
    IMMUTABLE
    PARALLEL SAFE
    STRICT
AS $$ SELECT lower(public.unaccent('public.unaccent'::regdictionary, $1)) $$;
