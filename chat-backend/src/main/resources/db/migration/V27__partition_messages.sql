-- V27 — Cấu hình Phân vùng bảng (Table Partitioning) cho bảng messages

-- 1. Xóa các ràng buộc khóa ngoại vật lý trỏ tới messages(id) từ các bảng khác
ALTER TABLE message_reactions DROP CONSTRAINT IF EXISTS message_reactions_message_id_fkey;
ALTER TABLE message_pins DROP CONSTRAINT IF EXISTS message_pins_message_id_fkey;
ALTER TABLE message_pin_events DROP CONSTRAINT IF EXISTS message_pin_events_message_id_fkey;
ALTER TABLE message_bookmarks DROP CONSTRAINT IF EXISTS message_bookmarks_message_id_fkey;
ALTER TABLE user_message_hidden DROP CONSTRAINT IF EXISTS user_message_hidden_message_id_fkey;
ALTER TABLE messages DROP CONSTRAINT IF EXISTS messages_reply_to_message_id_fkey;

-- 2. Đổi tên bảng messages hiện tại thành messages_old
ALTER TABLE messages RENAME TO messages_old;

-- 3. Xóa toàn bộ chỉ mục cũ trên messages_old để tránh trùng tên khi tạo lại
DROP INDEX IF EXISTS idx_messages_active;
DROP INDEX IF EXISTS idx_messages_attachment_name_trgm;
DROP INDEX IF EXISTS idx_messages_conv_has_url_created;
DROP INDEX IF EXISTS idx_messages_conversation_created_desc;
DROP INDEX IF EXISTS idx_messages_forward_batch;
DROP INDEX IF EXISTS idx_messages_forwarded_from;
DROP INDEX IF EXISTS idx_messages_reply_to;
DROP INDEX IF EXISTS idx_messages_sender_created_desc;
DROP INDEX IF EXISTS idx_messages_text_trgm;
DROP INDEX IF EXISTS uniq_messages_sender_client_id;

-- 4. Tạo bảng messages phân vùng mới (Partitioned Table)
-- Khóa chính bắt buộc phải chứa cột phân vùng created_at
CREATE TABLE messages (
    id                        character varying(40)    NOT NULL,
    conversation_id           character varying(40)    NOT NULL,
    sender_id                 character varying(40)    NOT NULL,
    client_message_id         character varying(64),
    content_type              character varying(16)    NOT NULL DEFAULT 'text'::character varying,
    text                      text,
    created_at                timestamp with time zone NOT NULL DEFAULT now(),
    edited_at                 timestamp with time zone,
    deleted_at                timestamp with time zone,
    recalled_at               timestamp with time zone,
    reply_to_message_id       character varying(40),
    reply_to_snippet          character varying(80),
    reply_to_sender_name      character varying(128),
    reply_to_is_recalled      boolean                  NOT NULL DEFAULT false,
    forwarded_from_message_id character varying(40),
    forward_batch_id          character varying(40),
    has_url                   boolean                  NOT NULL DEFAULT false,
    first_url                 text,
    metadata                  jsonb,
    PRIMARY KEY (id, created_at)
) PARTITION BY RANGE (created_at);

-- 5. Tạo các phân vùng (Partitions)
-- Phân vùng dữ liệu lịch sử trước năm 2026
CREATE TABLE messages_earlier PARTITION OF messages
    FOR VALUES FROM (MINVALUE) TO ('2026-01-01 00:00:00+00');

-- Phân vùng tháng cho năm 2026
CREATE TABLE messages_y2026m01 PARTITION OF messages FOR VALUES FROM ('2026-01-01 00:00:00+00') TO ('2026-02-01 00:00:00+00');
CREATE TABLE messages_y2026m02 PARTITION OF messages FOR VALUES FROM ('2026-02-01 00:00:00+00') TO ('2026-03-01 00:00:00+00');
CREATE TABLE messages_y2026m03 PARTITION OF messages FOR VALUES FROM ('2026-03-01 00:00:00+00') TO ('2026-04-01 00:00:00+00');
CREATE TABLE messages_y2026m04 PARTITION OF messages FOR VALUES FROM ('2026-04-01 00:00:00+00') TO ('2026-05-01 00:00:00+00');
CREATE TABLE messages_y2026m05 PARTITION OF messages FOR VALUES FROM ('2026-05-01 00:00:00+00') TO ('2026-06-01 00:00:00+00');
CREATE TABLE messages_y2026m06 PARTITION OF messages FOR VALUES FROM ('2026-06-01 00:00:00+00') TO ('2026-07-01 00:00:00+00');
CREATE TABLE messages_y2026m07 PARTITION OF messages FOR VALUES FROM ('2026-07-01 00:00:00+00') TO ('2026-08-01 00:00:00+00');
CREATE TABLE messages_y2026m08 PARTITION OF messages FOR VALUES FROM ('2026-08-01 00:00:00+00') TO ('2026-09-01 00:00:00+00');
CREATE TABLE messages_y2026m09 PARTITION OF messages FOR VALUES FROM ('2026-09-01 00:00:00+00') TO ('2026-10-01 00:00:00+00');
CREATE TABLE messages_y2026m10 PARTITION OF messages FOR VALUES FROM ('2026-10-01 00:00:00+00') TO ('2026-11-01 00:00:00+00');
CREATE TABLE messages_y2026m11 PARTITION OF messages FOR VALUES FROM ('2026-11-01 00:00:00+00') TO ('2026-12-01 00:00:00+00');
CREATE TABLE messages_y2026m12 PARTITION OF messages FOR VALUES FROM ('2026-12-01 00:00:00+00') TO ('2027-01-01 00:00:00+00');

-- Phân vùng mặc định để tránh lỗi ghi dữ liệu tương lai
CREATE TABLE messages_default PARTITION OF messages DEFAULT;

-- 6. Di chuyển dữ liệu cũ từ messages_old sang messages
INSERT INTO messages (
    id, conversation_id, sender_id, client_message_id, content_type, text,
    created_at, edited_at, deleted_at, recalled_at, reply_to_message_id,
    reply_to_snippet, reply_to_sender_name, reply_to_is_recalled,
    forwarded_from_message_id, forward_batch_id, has_url, first_url, metadata
)
SELECT
    id, conversation_id, sender_id, client_message_id, content_type, text,
    created_at, edited_at, deleted_at, recalled_at, reply_to_message_id,
    reply_to_snippet, reply_to_sender_name, reply_to_is_recalled,
    forwarded_from_message_id, forward_batch_id, has_url, first_url, metadata
FROM messages_old;

-- 7. Xóa bảng dữ liệu cũ
DROP TABLE messages_old;

-- 8. Thiết lập các ràng buộc khóa ngoại từ messages trỏ tới các bảng khác
ALTER TABLE messages ADD CONSTRAINT messages_conversation_id_fkey FOREIGN KEY (conversation_id) REFERENCES conversations(id) ON DELETE CASCADE;
ALTER TABLE messages ADD CONSTRAINT messages_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES users(id);

-- 9. Tạo lại toàn bộ chỉ mục (Indexes) trên bảng phân vùng mới
CREATE INDEX idx_messages_active ON messages (conversation_id, created_at DESC) WHERE deleted_at IS NULL AND recalled_at IS NULL;
CREATE INDEX idx_messages_attachment_name_trgm ON messages USING gin (lower(metadata ->> 'attachment_name'::text) gin_trgm_ops);
CREATE INDEX idx_messages_conv_has_url_created ON messages (conversation_id, created_at DESC) WHERE has_url = true;
CREATE INDEX idx_messages_conversation_created_desc ON messages (conversation_id, created_at DESC);
CREATE INDEX idx_messages_forward_batch ON messages (forward_batch_id) WHERE forward_batch_id IS NOT NULL;
CREATE INDEX idx_messages_forwarded_from ON messages (forwarded_from_message_id) WHERE forwarded_from_message_id IS NOT NULL;
CREATE INDEX idx_messages_reply_to ON messages (reply_to_message_id) WHERE reply_to_message_id IS NOT NULL;
CREATE INDEX idx_messages_sender_created_desc ON messages (sender_id, created_at DESC);
CREATE INDEX idx_messages_text_trgm ON messages USING gin (lower(text) gin_trgm_ops);

-- Cột phân vùng (created_at) bắt buộc phải có mặt trong chỉ mục UNIQUE của bảng phân vùng
CREATE UNIQUE INDEX uniq_messages_sender_client_id ON messages (sender_id, client_message_id, created_at) WHERE client_message_id IS NOT NULL;
