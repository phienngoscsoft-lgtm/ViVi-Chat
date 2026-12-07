# Data Model: My Documents đợt 2 — dung lượng, lưu tạm và dọn dẹp

**Feature**: 031-my-documents-storage | **Date**: 2026-08-02

## Tổng quan thay đổi

| Bảng | Thay đổi | Migration |
|---|---|---|
| `my_document_items` | **Bảng mới** — mỗi dòng là một nội dung chiếm dung lượng trong kho | `V52__my_document_items.sql` |
| `attachments` | **Gỡ** `storage_class` + `expires_at` (đợt 1 đặt nhầm chỗ, xem [research.md](research.md) R1) | `V53__drop_attachment_storage_class.sql` |
| `messages`, `conversations` | Không đổi | không |

Hai migration tách rời **có chủ đích**: V52 dựng và nạp dữ liệu, V53 mới dọn cột cũ. Nếu phải lùi, lùi V53 trước mà không mất dữ liệu nào của V52.

---

## 1. `my_document_items` — mục chiếm dung lượng trong kho

```sql
-- V52__my_document_items.sql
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
    CONSTRAINT my_document_items_expiry_matches_class
        CHECK ((storage_class = 'TEMPORARY') = (expires_at IS NOT NULL))
);

CREATE INDEX idx_mdi_owner_class      ON my_document_items (owner_id, storage_class);
CREATE INDEX idx_mdi_owner_size       ON my_document_items (owner_id, size_bytes DESC, created_at DESC);
CREATE INDEX idx_mdi_expiry           ON my_document_items (expires_at)
    WHERE storage_class = 'TEMPORARY';
CREATE INDEX idx_mdi_attachment       ON my_document_items (attachment_id);
```

| Cột | Ý nghĩa |
|---|---|
| `message_id` | Id tin trong kho. Là khoá chính: một tin ứng đúng một mục. |
| `owner_id` | Chủ kho. Mọi truy vấn dung lượng đi theo cột này. |
| `conversation_id` | Id kho. Dư thừa về mặt logic (suy được từ `owner_id`) nhưng cần cho đường dọn mồ côi và cho việc xác minh khi xoá. |
| `attachment_id` | Tệp mà mục này trỏ tới. **Có thể trùng nhau giữa nhiều dòng** — cùng một tệp lưu hai lần, hoặc dùng chung với tin ở hội thoại khác. |
| `size_bytes` | Chụp lại từ `attachments.size_bytes` lúc tạo mục, để phép tính dung lượng không phải chạm bảng `messages` phân mảnh. Kích thước tệp không đổi sau khi upload nên bản chụp không trôi. |
| `kind` | Nhóm hiển thị trong phân rã dung lượng, suy từ `content_type` của tin. |
| `storage_class` | `PERMANENT` — tính vào dung lượng, sống tới khi người dùng xoá. `TEMPORARY` — không tính vào dung lượng, tự xoá khi tới `expires_at`. |
| `expires_at` | Mốc hết hạn, chỉ có khi `TEMPORARY`. Ràng buộc ở DB chứ không chỉ ở tầng ứng dụng. |

**Không có khoá ngoại tới `messages`** — bảng đó phân mảnh theo thời gian nên FK không dựng được (cùng lý do V27 phải bỏ FK của `message_pins`). Hệ quả: dòng mồ côi là có thật khi tin bị xoá qua một đường khác, và được dọn định kỳ (mục 4).

Chỉ nội dung **có tệp** mới sinh dòng ở đây. Tin văn bản, liên kết, sticker, vị trí không chiếm dung lượng đáng kể nên không có mục (spec, Assumptions).

### Backfill

```sql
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
```

Mọi nội dung có sẵn trong kho nhận diện `PERMANENT` — đúng cam kết ở spec (Dependencies): người dùng không thấy nội dung cũ của mình bỗng dưng mang nhãn sắp hết hạn.

### Bất biến

1. **INV-01**: Mỗi tin có tệp trong kho có đúng một dòng `my_document_items`. Đảm bảo bởi khoá chính.
2. **INV-02**: `expires_at IS NOT NULL` khi và chỉ khi `storage_class = 'TEMPORARY'`. Đây là món nợ đợt 1 ghi ở INV-09 của 030 — đợt này trả bằng CHECK ở DB.
3. **INV-03**: Mức đã dùng chỉ cộng dòng `PERMANENT`, và cộng **distinct theo `attachment_id`** (FR-002, FR-003).
4. **INV-04**: Chỉ tin thuộc hội thoại `type='self'` mới có dòng ở bảng này (FR-028).
5. **INV-05**: Xoá dòng ở đây luôn đi kèm xoá cứng tin tương ứng; không có trạng thái "mục còn, tin mất" do đường xoá của feature này tạo ra.
6. **INV-06**: Object trên storage chỉ bị xoá khi không còn **bất kỳ** tin nhắn nào tham chiếu `attachment_id` đó — kể cả tin ngoài kho (FR-015, FR-024).
7. **INV-07**: Đổi hạn mức trong cấu hình không sinh ra bất kỳ lệnh UPDATE hay DELETE nào lên bảng này (FR-016).

---

## 2. `attachments` — trả lại hai cột đặt nhầm

```sql
-- V53__drop_attachment_storage_class.sql
ALTER TABLE attachments
    DROP COLUMN storage_class,
    DROP COLUMN expires_at;
```

An toàn vì đợt 1 tự ghi nhận (030 INV-11) rằng chưa có luồng nào ghi `TEMPORARY`: toàn bộ dòng hiện có mang giá trị mặc định `PERMANENT` và chưa từng được đọc ở đâu. Không có dữ liệu nào để mất.

Kèm theo: gỡ `StorageClass` + `expiresAt` khỏi `AttachmentEntity`.

---

## 3. Phép tính dung lượng

**Mức đã dùng** (FR-001 → FR-004):

```sql
SELECT COALESCE(SUM(size_bytes), 0)
FROM (
    SELECT DISTINCT ON (attachment_id) attachment_id, size_bytes
    FROM my_document_items
    WHERE owner_id = :ownerId AND storage_class = 'PERMANENT'
) AS unique_files;
```

**Phân rã theo loại** (FR-005): cùng tập con ở trên, nhóm theo `kind`, trả `bytes` + `count` cho từng nhóm. Tổng các nhóm bằng đúng mức đã dùng — với một tệp xuất hiện ở hai `kind` khác nhau thì điều này sẽ vỡ, nhưng `kind` suy từ `content_type` của tin nên cùng một tệp luôn cho cùng một `kind`.

**Trạng thái hạn mức**: `usedBytes ≥ quotaBytes` → đã vượt; `usedBytes ≥ quotaBytes × warnPercent / 100` → gần đầy.

---

## 4. Vòng đời của một mục

```text
                 lưu / gửi vào kho
                         │
          ┌──────────────┴──────────────┐
   kho chưa vượt trần            kho đã vượt trần
          │                              │
     PERMANENT                      TEMPORARY (expires_at = now + ttl)
          │                              │
          │                 ┌────────────┴─────────────┐
          │        người dùng "giữ dài hạn"       tới hạn
          │        (chỉ khi còn đủ chỗ)               │
          │                 │                          │
          └────────►  PERMANENT                  XOÁ THẬT
                            │                          │
                   người dùng xoá ở màn dọn dẹp ───────┘
                            │
                        XOÁ THẬT
```

**XOÁ THẬT** gồm ba bước, theo đúng thứ tự, trong một transaction:

1. Xoá dòng `my_document_items`.
2. Xoá cứng tin nhắn qua `MessagePurgeService.purge` (dọn cả dữ liệu con).
3. Nhờ `AttachmentReferenceCleaner` xoá object — **chỉ khi** không còn tin nào khác tham chiếu.

Không có trạng thái trung gian nào khác. Kho không có soft-delete: mục đích của thao tác là lấy lại chỗ ngay ([research.md](research.md) R4).

---

## 5. Dọn dòng mồ côi

Vì không có FK tới `messages`, một dòng có thể trỏ tới tin không còn tồn tại — khi tin trong kho bị xoá cứng bởi `MessageGcJob` qua một đường khác. Job hết hạn nhân tiện dọn luôn: dòng nào có `message_id` không còn trong `messages` thì xoá, đi qua cùng bước kiểm tham chiếu object. Cùng cách `message_pins` đang sống với pin mồ côi từ V27.

---

## 6. Quan hệ với các thực thể đang có

| Thực thể | Quan hệ | Ghi chú |
|---|---|---|
| `attachments` | Nhiều mục có thể trỏ cùng một dòng | Nguồn của `size_bytes`; vòng đời object do INV-06 quyết định, không do mục quyết định |
| `messages` | 1–1 theo `message_id`, không FK | Bảng phân mảnh; dòng mồ côi dọn định kỳ |
| `user_message_hidden` | Không dùng trong kho ở đợt này | Đợt 1 dùng ẩn tin làm cách xoá mục; đợt 2 thay bằng xoá thật (FR-023). Dòng ẩn cũ nếu có thì vô hại: mục đã xoá thì không còn gì để ẩn |
| `message_bookmarks` | Song song, không giao nhau | FR-029 — không đụng |
| Hội thoại 1-1 / nhóm | Không sinh dòng nào ở bảng này | FR-028 — hạn mức chỉ áp cho kho |
