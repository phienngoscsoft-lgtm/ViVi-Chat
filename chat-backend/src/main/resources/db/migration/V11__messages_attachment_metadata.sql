-- Feature 008 — Attachment Media. Mở rộng bảng `messages` để lưu metadata
-- của ảnh/video kèm theo (URL đã có sẵn ở V1). Tất cả nullable: tin chỉ-text
-- không touch cột này, tin attachment set đủ.
--
-- Quy ước content_type: text (V1, mặc định) | image | video | file (009) |
-- sticker (011) | contact (012). Để string VARCHAR cho dễ migrate (xem
-- MessageContentType.java).

ALTER TABLE messages
    ADD COLUMN attachment_mime        varchar(64),
    ADD COLUMN attachment_size        bigint,
    ADD COLUMN attachment_name        varchar(255),
    ADD COLUMN attachment_width       integer,
    ADD COLUMN attachment_height      integer,
    ADD COLUMN attachment_duration_ms bigint;
