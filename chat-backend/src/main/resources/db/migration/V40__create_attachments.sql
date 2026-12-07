-- V40 — Feature 016: Secure attachment access.
-- Bảng attachments quản lý vòng đời file đính kèm (PENDING → ATTACHED → DELETED).
-- Tham chiếu message ↔ attachment lưu trong messages.metadata->>'attachment_id'
-- (jsonb, không thêm cột vật lý — jdbcSave serialize metadata nguyên khối).

CREATE TABLE attachments (
    id           varchar(40)  PRIMARY KEY,
    -- CASCADE: xoá user (hiếm — chủ yếu dọn dữ liệu test) kéo theo hồ sơ upload;
    -- object trên storage do GC job xử lý độc lập.
    uploader_id  varchar(40)  NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    object_key   varchar(255) NOT NULL UNIQUE,
    mime         varchar(100) NOT NULL,
    size_bytes   bigint       NOT NULL,
    name         varchar(100) NOT NULL,
    width        int,
    height       int,
    duration_ms  bigint,
    -- PENDING: đã upload, chưa gắn vào tin nhắn nào.
    -- ATTACHED: đã gắn vào >=1 tin nhắn (chỉ khi verified=true).
    -- DELETED: object đã xoá khỏi storage (verify fail / orphan GC / purge).
    status       varchar(20)  NOT NULL DEFAULT 'PENDING'
                 CHECK (status IN ('PENDING', 'ATTACHED', 'DELETED')),
    -- true = nội dung thật đã kiểm chứng (multipart: lúc upload; presign: lúc attach).
    verified     boolean      NOT NULL DEFAULT false,
    created_at   timestamptz  NOT NULL DEFAULT now(),
    attached_at  timestamptz
);

-- AttachmentGcJob quét PENDING quá hạn mồ côi.
CREATE INDEX idx_attachments_status_created ON attachments (status, created_at);

-- Đếm tham chiếu message → attachment (refresh URL + GC giữ object dùng chung).
CREATE INDEX idx_messages_metadata_attachment_id
    ON messages (((metadata ->> 'attachment_id')))
    WHERE (metadata ->> 'attachment_id') IS NOT NULL;
