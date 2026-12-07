# Implementation Plan: Lịch sử cuộc gọi

**Branch**: `046-call-history` | **Spec**: [spec.md](spec.md)

Không thêm bảng/migration — dữ liệu đã có ở `calls` + `call_participants` (V43).
Package mới `chat/call/history/`: `CallHistoryRepository` (một truy vấn native đi từ `call_participants`,
JOIN `calls`/`conversations`, LEFT JOIN `conversation_members` để áp `history_cleared_at`, subquery lấy người
kia của DM), `CallHistoryItem` (quy kết cục về góc nhìn người xem; "đã nghe" = trạng thái JOINED/LEFT vì
`joined_at` chỉ có khi webhook LiveKit về), `CallHistoryService` (con trỏ base64url `(ring_started_at, id)`),
`CallHistoryController` `GET /api/calls/history`.
Frontend: `data/models/call_history.dart`, `data/call_history_repository.dart` — màn tab làm cùng giao diện Viber.
Test: `CallHistoryIT` (12 ca), `call_history_test.dart`.
