# Data Model: Secure Attachment Access

**Feature**: 016-secure-attachment-access | **Date**: 2026-07-11

## Bảng mới: `attachments` (migration V40)

| Cột | Kiểu | Ràng buộc | Ghi chú |
|-----|------|-----------|---------|
| `id` | UUID | PK | Sinh bởi backend lúc upload/presign (giữ tương thích `UploadResponse.id` hiện có) |
| `uploader_id` | BIGINT | NOT NULL, FK → users(id) | Người upload |
| `object_key` | VARCHAR(255) | NOT NULL, UNIQUE | Vị trí trên MinIO, vd `img/2026/07/uuid.jpg` |
| `mime` | VARCHAR(100) | NOT NULL | Presign: mime khai báo → ghi đè bằng mime thật sau verify; multipart: mime Tika |
| `size_bytes` | BIGINT | NOT NULL | Như trên (khai báo → thật) |
| `name` | VARCHAR(100) | NOT NULL | Tên hiển thị đã sanitize |
| `width` / `height` | INT | NULL | Ảnh |
| `duration_ms` | BIGINT | NULL | Video/audio |
| `status` | VARCHAR(20) | NOT NULL | `PENDING` / `ATTACHED` / `DELETED` |
| `verified` | BOOLEAN | NOT NULL DEFAULT false | true = nội dung đã kiểm chứng (multipart lúc upload; presign sau verifyAndAttach) |
| `created_at` | TIMESTAMPTZ | NOT NULL | |
| `attached_at` | TIMESTAMPTZ | NULL | Thời điểm chuyển ATTACHED |

**Index**: `idx_attachments_status_created (status, created_at)` — phục vụ GC quét PENDING quá hạn.

## Sửa bảng `messages` (migration V40)

| Cột mới | Kiểu | Ràng buộc | Ghi chú |
|---------|------|-----------|---------|
| `attachment_id` | UUID | NULL, FK → attachments(id) | NULL với tin không đính kèm. Nhiều message có thể trỏ cùng một attachment (forward) |

Các cột `attachment_url/mime/size/name/width/height/duration_ms` hiện có **giữ nguyên** (metadata render + nguồn backfill); sau feature này `attachment_url` không còn được dùng để cấp link tải.

**Index**: `idx_messages_attachment_id (attachment_id) WHERE attachment_id IS NOT NULL` — phục vụ đếm tham chiếu khi GC.

## Backfill (migration V41)

```sql
-- Mỗi attachment_url distinct → 1 row ATTACHED (verified=true, dữ liệu cũ coi như đã tin cậy)
INSERT INTO attachments (id, uploader_id, object_key, mime, size_bytes, name, width, height, duration_ms,
                         status, verified, created_at, attached_at)
SELECT gen_random_uuid(), m.sender_id,
       regexp_replace(m.attachment_url, '^https?://[^/]+/[^/]+/', ''),  -- strip <base>/<bucket>/
       COALESCE(m.attachment_mime, 'application/octet-stream'),
       COALESCE(m.attachment_size, 0), COALESCE(m.attachment_name, 'file'),
       m.attachment_width, m.attachment_height, m.attachment_duration_ms,
       'ATTACHED', true, m.created_at, m.created_at
FROM (SELECT DISTINCT ON (attachment_url) * FROM messages
      WHERE attachment_url IS NOT NULL ORDER BY attachment_url, created_at) m;

UPDATE messages SET attachment_id = a.id
FROM attachments a
WHERE messages.attachment_url IS NOT NULL
  AND regexp_replace(messages.attachment_url, '^https?://[^/]+/[^/]+/', '') = a.object_key;
```

(Chi tiết regex chốt lúc implement — phải khớp mọi biến thể `public-base-url` từng dùng trong dữ liệu thật; task implement có bước kiểm tra `SELECT count(*)` message có url mà không match được row.)

## Vòng đời trạng thái `Attachment`

```
   upload/presign          verifyAndAttach OK            GC message cuối cùng purge
PENDING ────────────────► ATTACHED ────────────────────► DELETED (object đã xoá)
   │                                                        ▲
   │  verify FAIL (sai mime/size)  → xoá object ──────────►│
   │  quá orphan-hours (24h) chưa attach → AttachmentGcJob ┘
```

Quy tắc chuyển trạng thái:
- `PENDING → ATTACHED`: chỉ khi `verified=true` (multipart) hoặc verify tại chỗ thành công (presign); thực hiện trong cùng transaction lưu message.
- `PENDING → DELETED`: verify fail (đồng bộ) hoặc orphan GC (định kỳ). Object MinIO bị xoá trước, row đánh dấu sau (delete idempotent — retry an toàn).
- `ATTACHED → DELETED`: chỉ bởi `MessageGcJob` khi purge message cuối cùng còn tham chiếu.
- Attach một attachment `DELETED` hoặc của uploader khác → `ApiException` 400/403.

## Quan hệ & quy tắc quyền

- `Attachment 1 — N Message` (qua `messages.attachment_id`): căn cứ cấp quyền tải. Người dùng U được cấp link cho attachment A ⇔ tồn tại message M sống (không recall, không hard-delete, không hide-for-U) có `M.attachment_id = A.id` và U là thành viên conversation chứa M (FR-002, FR-005).
- `Attachment.uploader_id`: dùng cho quy tắc "chỉ uploader gắn được attachment PENDING của mình vào tin nhắn" (chống dùng attachmentId của người khác).

## Cấu hình mới (`application.yml` → `AppProperties`)

| Key | Mặc định | Ý nghĩa |
|-----|----------|---------|
| `app.storage.download-url-ttl-minutes` | 15 | TTL presigned GET (FR-003) |
| `app.attachment.orphan-hours` | 24 | Hạn mồ côi trước khi GC (FR-009) |
| `app.attachment.gc-cron` | `0 30 2 * * *` | Chu kỳ AttachmentGcJob (sau MessageGcJob 2:00 để tránh chồng) |
