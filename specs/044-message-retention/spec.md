# Feature Specification: Chính sách lưu giữ tin nhắn

**Feature Branch**: `044-message-retention` | **Created**: 2026-12-07 | **Status**: Implemented

**Input**: "Chính sách tự xoá tin cũ hơn N ngày (cấu hình máy chủ), có thể tắt để giữ vĩnh viễn."

## User Scenarios & Testing

### User Story 1 - Công ty đặt thời hạn giữ tin (P1)
Quản trị máy chủ đặt `APP_MESSAGE_RETENTION_DAYS=365`. Mỗi đêm hệ thống xoá vĩnh viễn mọi tin (kèm tệp không còn ai dùng)
cũ hơn 365 ngày, ghi một dòng nhật ký kiểm toán tổng kết.

**Acceptance**: tin cũ hơn hạn — dù còn sống, đã xoá hay đã thu hồi — bị xoá; tin mới hơn còn nguyên; có `MESSAGES_EXPIRED`.

### User Story 2 - Giữ vĩnh viễn (P1)
Mặc định `0` = không xoá gì (giữ nguyên hành vi trước đây).

### User Story 3 - Người dùng biết chính sách (P2)
Khi có thời hạn, Cài đặt → Chung hiện "tin nhắn và tệp cũ hơn N ngày được tự động xoá vĩnh viễn".

### Edge Cases
- Cấu hình < 30 ngày → nâng lên 30 (chống lỗi gõ xoá sạch lịch sử).
- Lần bật đầu với nhiều năm lịch sử → mỗi đêm xoá tối đa `max-per-run` (50.000), phần còn lại các đêm sau.
- Tệp được nhiều tin dùng chung (chuyển tiếp) → chỉ xoá object khi tin cuối cùng dùng nó bị xoá.
- Dữ liệu con (reaction, ghim, bookmark, bình chọn…) xoá cùng tin qua `MessagePurgeService`.

## Requirements
- **FR-001**: `app.message.retention.days` (0 = tắt, sàn 30), lịch `cron` (2:15), `batch-size`, `max-per-run`.
- **FR-002**: Xoá qua `MessagePurgeService` + `AttachmentReferenceCleaner` (cùng đường với GC, không để dữ liệu mồ côi).
- **FR-003**: Ghi `MESSAGES_EXPIRED` với số tin đã xoá.
- **FR-004**: `GET /api/retention-policy` → `{ messageRetentionDays }` cho người dùng đã đăng nhập.

## Success Criteria
- **SC-001**: Sau đêm chạy, không còn tin nào cũ hơn hạn (khi số tin quá hạn ≤ max-per-run).
- **SC-002**: Tắt (0) → không tin nào bị chính sách xoá.

## Assumptions
- Một thời hạn cho toàn hệ thống (không theo nhóm/hội thoại, không legal hold) ở v1.
- "Tài liệu của tôi" (My Documents) có vòng đời riêng, không nằm trong chính sách này.
