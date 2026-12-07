# Implementation Plan: Chính sách lưu giữ tin nhắn

**Branch**: `044-message-retention` | **Spec**: [spec.md](spec.md)

- `MessageRetentionProperties` (`app.message.retention.*`), `MessageRetentionJob` (@Scheduled 2:15, giữa message GC 2:00
  và attachment GC 2:30), truy vấn `MessageRepository.findCreatedBefore` phân trang con trỏ `(created_at, id)` như GC —
  điều kiện `created_at` cũng là khoá partition nên chỉ quét partition cũ.
- Xoá từng tin qua `AttachmentReferenceCleaner` + `MessagePurgeService` (điểm xoá cứng duy nhất).
- Audit `MESSAGES_EXPIRED` (`AuditEntry.systemAction`).
- `RetentionPolicyController` `GET /api/retention-policy`; frontend `MessageRetentionNotice` trong Cài đặt → Chung.
- Không migration.
- Test: `MessageRetentionJobIT` (xoá đúng, tắt, trần mỗi đêm, sàn 30), `RetentionPolicyControllerIT`.
