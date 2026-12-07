-- Feature 031 — Mục chiếm dung lượng trong kho cá nhân "My Documents".
--
-- VÌ SAO CÓ BẢNG NÀY, thay vì dùng hai cột V50 đã thêm vào `attachments`:
-- 030 INV-06 cho bản sao trong kho trỏ tới CÙNG attachment_id với tin gốc —
-- không nhân bản object. Nghĩa là một dòng `attachments` có thể vừa thuộc kho
-- vừa thuộc một tin trong DM. Đánh nhãn TEMPORARY + hết hạn lên dòng đó thì tới
-- hạn sẽ xoá mất file của tin nhắn NGOÀI kho — người dùng chưa từng yêu cầu.
--
-- Diện lưu trữ là quan hệ "người dùng ↔ mục trong kho", không phải thuộc tính
-- của byte trên đĩa. Nên nó thuộc về bảng này. V53 gỡ hai cột đặt nhầm chỗ.
CREATE TABLE my_document_items (
    message_id      varchar(40)  PRIMARY KEY,
    owner_id        varchar(40)  NOT NULL,
    conversation_id varchar(40)  NOT NULL,
    attachment_id   varchar(40)  NOT NULL,
    size_bytes      bigint       NOT NULL CHECK (size_bytes >= 0),
    kind            varchar(16)  NOT NULL
        CHECK (kind IN ('image', 'video', 'file', 'audio')),
    storage_class   varchar(16)  NOT NULL
        CHECK (storage_class IN ('PERMANENT', 'TEMPORARY')),
    expires_at      timestamptz,
    created_at      timestamptz  NOT NULL,
    -- INV-02: món nợ 030 INV-09 ghi lại — đợt 1 hoãn vì chưa luồng nào sinh
    -- TEMPORARY, đợt 2 có luồng ghi nên trả nợ ngay tại tầng DB.
    CONSTRAINT my_document_items_expiry_matches_class
        CHECK ((storage_class = 'TEMPORARY') = (expires_at IS NOT NULL))
);

-- KHÔNG có khoá ngoại tới `messages`: bảng đó phân mảnh theo thời gian nên FK
-- không dựng được (cùng lý do V27 phải bỏ FK của message_pins). Dòng mồ côi
-- được MyDocumentsExpiryJob dọn định kỳ.

CREATE INDEX idx_mdi_owner_class ON my_document_items (owner_id, storage_class);
CREATE INDEX idx_mdi_owner_size  ON my_document_items (owner_id, size_bytes DESC, created_at DESC);
CREATE INDEX idx_mdi_expiry      ON my_document_items (expires_at)
    WHERE storage_class = 'TEMPORARY';
CREATE INDEX idx_mdi_attachment  ON my_document_items (attachment_id);

-- Backfill: mọi nội dung có file đang nằm trong kho nhận diện PERMANENT.
-- Người dùng không được thấy nội dung cũ của mình bỗng mang nhãn sắp hết hạn.
-- ON CONFLICT DO NOTHING để migration chạy lại được mà không vỡ.
INSERT INTO my_document_items (
    message_id, owner_id, conversation_id, attachment_id,
    size_bytes, kind, storage_class, expires_at, created_at)
SELECT m.id, c.created_by, c.id, a.id,
       a.size_bytes, m.content_type, 'PERMANENT', NULL, m.created_at
FROM messages m
JOIN conversations c ON c.id = m.conversation_id AND c.type = 'self'
JOIN attachments a   ON a.id = m.metadata ->> 'attachment_id'
WHERE m.deleted_at IS NULL
  AND m.recalled_at IS NULL
  AND m.content_type IN ('image', 'video', 'file', 'audio')
ON CONFLICT (message_id) DO NOTHING;

COMMENT ON TABLE my_document_items IS
    'Feature 031 — nội dung chiếm dung lượng trong kho cá nhân; 1 dòng ↔ 1 tin có file';
COMMENT ON COLUMN my_document_items.size_bytes IS
    'Chụp từ attachments.size_bytes lúc tạo — kích thước file không đổi sau upload nên không trôi';
COMMENT ON COLUMN my_document_items.attachment_id IS
    'Có thể trùng giữa nhiều dòng: cùng file lưu hai lần, hoặc dùng chung với tin ngoài kho';
