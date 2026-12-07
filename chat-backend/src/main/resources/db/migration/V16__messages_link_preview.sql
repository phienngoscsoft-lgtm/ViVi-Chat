-- V16 — Feature 017 — Rich Link Preview.
-- Sau khi V15 đánh dấu has_url/first_url tại write-time, LinkPreviewFetcher
-- chạy ASYNC fetch HTML của first_url, parse Open Graph meta
-- (og:title/og:description/og:image/og:site_name) và lưu vào 4 cột dưới.
-- Khi fetch xong, server publish event `message.link_preview.updated` qua
-- Centrifugo để client swap card render.
--
-- Tất cả 4 cột nullable; preview là best-effort: fetch lỗi (timeout, 4xx,
-- 5xx, SSRF-blocked) → giữ NULL, FE fallback render URL plain.

ALTER TABLE messages
    ADD COLUMN link_title       TEXT NULL,
    ADD COLUMN link_description TEXT NULL,
    ADD COLUMN link_image_url   TEXT NULL,
    ADD COLUMN link_site_name   VARCHAR(120) NULL;
