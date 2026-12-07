-- PERF-05 — Index cho các tab Ảnh / Video / File / Ghi âm trong màn thông tin hội thoại.
--
-- Vấn đề: ConversationMediaService lọc theo content_type nhưng không index nào trên
-- `messages` chứa cột này. Đo trên hội thoại 1 triệu tin: mở tab "Ảnh" mất 235ms với kế
-- hoạch Parallel Seq Scan trên MỌI partition — quét sạch 1 triệu dòng chỉ để kết luận
-- "không có ảnh nào". Sau khi có index: 0,4ms (Index Scan).
--
-- Tab "Link" đã có index partial đúng kiểu này (idx_messages_conv_has_url_created
-- ... WHERE has_url = true) từ trước; các tab còn lại bị bỏ quên.
--
-- Tách hai index thay vì một index chung trên content_type để bám đúng hai truy vấn thật:
-- tab Ảnh/Video dùng cái đầu, tab File và tab Ghi âm dùng cái sau. Index partial nhỏ hơn
-- nhiều so với index đầy đủ vì chỉ chứa dòng media.
--
-- Index đặt ở bảng CHA: Postgres tự lan xuống mọi partition hiện có, và partition mới do
-- MessagePartitionScheduler tạo hằng tháng cũng tự thừa kế — không cần lặp lại migration.

-- ─────────────────────────────────────────────────────────────────────────────
-- Vì sao KHÔNG dùng CREATE INDEX CONCURRENTLY ở đây (liên quan PERF-03)
--
-- Đã thử và thất bại, có bằng chứng:
--   1. Postgres từ chối CONCURRENTLY trên chính bảng partition:
--      "cannot create index on partitioned table "messages" concurrently".
--   2. Đi đường vòng (CREATE ON ONLY ở cha → CONCURRENTLY từng partition → ATTACH) thì
--      chạy được thủ công, NHƯNG treo vĩnh viễn khi chạy trong Flyway: CONCURRENTLY phải
--      chờ MỌI transaction đang mở kết thúc, trong khi Flyway giữ một session
--      "idle in transaction" để nắm advisory lock → hai bên chờ nhau. Quan sát thực tế:
--      session CONCURRENTLY kẹt 45 phút, các context khác báo
--      "Number of retries exceeded while attempting to acquire PostgreSQL advisory lock".
--      Đây KHÔNG phải vấn đề riêng của test — trên production còn dễ xảy ra hơn vì luôn có
--      connection ứng dụng đang mở transaction.
--
-- Nên: build thẳng. Chi phí đo được là ~700ms trên bảng 3 triệu dòng (index partial chỉ
-- chứa dòng media nên rẻ), tức khoá ghi dưới một giây trong một lần deploy — chấp nhận được.
--
-- Nếu về sau bảng lớn tới mức không chấp nhận nổi khoảng khoá đó, cách đúng là chạy
-- CONCURRENTLY + ATTACH THỦ CÔNG ngoài Flyway (runbook vận hành), rồi thêm migration
-- CREATE INDEX IF NOT EXISTS để các môi trường khác vẫn hội tụ về cùng schema.
-- ─────────────────────────────────────────────────────────────────────────────

CREATE INDEX IF NOT EXISTS idx_messages_conv_media_created
    ON messages (conversation_id, created_at DESC)
    WHERE content_type IN ('image', 'video');

CREATE INDEX IF NOT EXISTS idx_messages_conv_doc_created
    ON messages (conversation_id, created_at DESC)
    WHERE content_type IN ('file', 'audio');
