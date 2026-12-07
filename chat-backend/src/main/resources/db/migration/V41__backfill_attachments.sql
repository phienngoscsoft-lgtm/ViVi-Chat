-- V41 — Feature 016 (FR-012): Backfill MỘT LẦN hồ sơ attachment cho tin nhắn
-- cũ đang lưu URL công khai trong metadata->>'attachment_url'.
--
-- Sau backfill, tin cũ và tin mới dùng CHUNG một cơ chế cấp link (presigned
-- GET theo attachment_object_key) — không còn nhánh xử lý legacy.
--
-- Idempotent: chỉ xử lý message chưa có attachment_id; insert ON CONFLICT
-- (object_key) DO NOTHING. Chạy lại an toàn.
--
-- id backfill deterministic theo md5(url) → tin forward cùng URL chia sẻ
-- cùng một row attachments (khớp quy tắc GC đếm tham chiếu).

-- 1. Tạo row attachments cho mỗi attachment_url distinct.
--    object_key = phần sau '<scheme>://<host>/<bucket>/' của URL cũ.
--    uploader = người gửi tin sớm nhất chứa URL đó.
INSERT INTO attachments (id, uploader_id, object_key, mime, size_bytes, name,
                         width, height, duration_ms, status, verified,
                         created_at, attached_at)
SELECT 'att_bf_' || substr(md5(l.url), 1, 24),
       l.sender_id,
       regexp_replace(l.url, '^https?://[^/]+/[^/]+/', ''),
       COALESCE(l.metadata ->> 'attachment_mime', 'application/octet-stream'),
       COALESCE((l.metadata ->> 'attachment_size')::bigint, 0),
       COALESCE(l.metadata ->> 'attachment_name', 'file'),
       (l.metadata ->> 'attachment_width')::int,
       (l.metadata ->> 'attachment_height')::int,
       (l.metadata ->> 'attachment_duration_ms')::bigint,
       'ATTACHED',
       true,   -- dữ liệu cũ đã qua verify multipart (feature 008) → tin cậy
       l.created_at,
       l.created_at
FROM (
    SELECT DISTINCT ON (m.metadata ->> 'attachment_url')
           m.metadata ->> 'attachment_url' AS url,
           m.sender_id,
           m.created_at,
           m.metadata
    FROM messages m
    WHERE m.metadata ->> 'attachment_url' IS NOT NULL
      AND m.metadata ->> 'attachment_id' IS NULL
    ORDER BY m.metadata ->> 'attachment_url', m.created_at
) l
ON CONFLICT (object_key) DO NOTHING;

-- 2. Gắn attachment_id + attachment_object_key vào metadata của message cũ.
UPDATE messages m
SET metadata = m.metadata || jsonb_build_object(
        'attachment_id', a.id,
        'attachment_object_key', a.object_key)
FROM attachments a
WHERE m.metadata ->> 'attachment_url' IS NOT NULL
  AND m.metadata ->> 'attachment_id' IS NULL
  AND regexp_replace(m.metadata ->> 'attachment_url', '^https?://[^/]+/[^/]+/', '') = a.object_key;

-- Sau migration, kiểm tra thủ công (quickstart.md):
--   SELECT count(*) FROM messages
--   WHERE metadata->>'attachment_url' IS NOT NULL
--     AND metadata->>'attachment_id' IS NULL;
-- Kết quả phải = 0 trước khi khoá bucket production.
