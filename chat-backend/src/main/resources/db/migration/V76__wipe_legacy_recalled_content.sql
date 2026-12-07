-- V76 — Xoá nốt nội dung còn sót của các tin thu hồi TRƯỚC bản này.
--
-- Trước rà soát DB 2026-09-26, thu hồi chỉ xoá `text`: metadata (tên tệp, danh thiếp,
-- vị trí, link preview, người được nhắc), `first_url`, trích đoạn trong các tin trả lời
-- và trong lịch sử ghim vẫn nằm lại. Trước đây chúng biến mất khi MessageGcJob xoá cứng
-- tin sau 30 ngày; từ bản này job GIỮ dòng "Tin nhắn đã được thu hồi" vĩnh viễn, nên
-- phải dọn ở đây, không thì nội dung đó ở lại mãi.
--
-- Chạy lại được và không đụng tin chưa thu hồi. Tin thu hồi hiện rất ít (DB dev lúc viết:
-- 0 dòng), và `recalled_at IS NOT NULL` dùng được partial index idx_messages_gc_candidates.

-- 1. Chính tin đã thu hồi: chỉ giữ tham chiếu object để job dọn còn xoá được tệp —
--    cùng dạng với MessageMetadata.withOnlyStorageReference().
UPDATE messages
SET text = NULL,
    first_url = NULL,
    has_url = false,
    metadata = nullif(jsonb_strip_nulls(jsonb_build_object(
                   'attachment_id', metadata -> 'attachment_id',
                   'attachment_object_key', metadata -> 'attachment_object_key')), '{}'::jsonb)
WHERE recalled_at IS NOT NULL
  AND (text IS NOT NULL OR first_url IS NOT NULL OR has_url
       OR (metadata - 'attachment_id' - 'attachment_object_key') <> '{}'::jsonb);

-- 2. Tin trả lời chép trích đoạn của tin đã thu hồi.
UPDATE messages reply
SET reply_to_snippet = NULL,
    reply_to_is_recalled = true
FROM messages original
WHERE reply.reply_to_message_id = original.id
  AND original.recalled_at IS NOT NULL
  AND (reply.reply_to_snippet IS NOT NULL OR NOT reply.reply_to_is_recalled);

-- 3. Lịch sử ghim chụp trích đoạn lúc ghim.
UPDATE message_pin_events event
SET message_preview = ''
FROM messages original
WHERE event.message_id = original.id
  AND original.recalled_at IS NOT NULL
  AND event.message_preview <> '';
