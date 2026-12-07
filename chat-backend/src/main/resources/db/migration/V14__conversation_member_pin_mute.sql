-- V14 — Feature 013 — Conversation Info Panel: per-user pin & mute.
-- Pin/Mute là per-user-per-conversation: mỗi user có thể ghim hoặc tắt
-- thông báo riêng cho từng hội thoại mà không ảnh hưởng đối phương.
--
-- Lưu trên conversation_members (đã là cầu nối N-N user↔conversation) thay
-- vì tạo bảng riêng — tránh JOIN thêm, tận dụng PK (conversation_id,user_id).
--
-- pinned_at TIMESTAMPTZ: NULL = không pin; timestamp = thời điểm pin. Sort
--   DESC NULLS LAST cho danh sách conversations (pinned lên đầu, mới-pin-trước).
-- muted_until TIMESTAMPTZ: NULL = không mute; timestamp tương lai = giới hạn
--   mute. Năm 9999-12-31 = mute vĩnh viễn ("đến khi mở lại"). Khi
--   muted_until <= now() client/server coi như unmuted (không cần API gỡ).

ALTER TABLE conversation_members
    ADD COLUMN pinned_at   TIMESTAMPTZ NULL,
    ADD COLUMN muted_until TIMESTAMPTZ NULL;

-- Index cho sort danh sách conversations theo pinned lên đầu:
-- WHERE user_id = :me ORDER BY pinned_at DESC NULLS LAST, ...
CREATE INDEX idx_conv_members_user_pinned
    ON conversation_members (user_id, pinned_at DESC NULLS LAST);
