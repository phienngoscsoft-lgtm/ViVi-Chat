# Data Model: Đổ chuông cuộc gọi khi app không mở (Android)

**Feature**: 018-call-background-ring | **Date**: 2026-07-17

Feature này **không thêm bảng/migration mới**. Dữ liệu bền vững tái dùng từ:

- `device_tokens` (V29) — token FCM theo user + platform; dọn token chết bởi
  `PushNotificationService.pruneInvalidTokens` + `DeviceTokenGcJob` (giữ nguyên).
- `calls`, `call_participants` (V43) — vòng đời cuộc gọi, nguồn sự thật cho guard
  `GET /api/calls/{id}` (giữ nguyên, không đổi state machine).

## Dữ liệu tức thời (transient) — payload FCM data message

### 1. Push mời gọi — `type=call_invite`

Sinh từ sự kiện outbox `call.invite` (kênh `system:{userId}`). Data-only, Android priority HIGH.

| Key | Kiểu (string) | Nguồn | Ghi chú |
|-----|---------------|-------|---------|
| `type` | `"call_invite"` | cố định | phân nhánh trong background handler |
| `callId` | `call_<ulid>` | event | id cuộc gọi |
| `conversationId` | `c_<id>` | event | để điều hướng/join |
| `isRoom` | `"true"/"false"` | event | nhãn nhóm trên UI |
| `mediaType` | `"audio"/"video"` | event | nhãn loại cuộc gọi (FR-002) |
| `callerName` | text | event `initiator.displayName` | hiển thị |
| `callerAvatarUrl` | URL (optional) | event `initiator.avatarUrl` | hiển thị |
| `at` | epoch ms | event | guard thời gian chống chuông ma (R3) |

Ràng buộc: KHÔNG chứa nội dung khác (FR-008). FCM data map là `Map<String,String>` — mọi giá trị
serialize thành chuỗi.

### 2. Push hủy chuông — `type=call_cancel`

Sinh từ sự kiện outbox `call.ring.stop` (kênh `system:{userId}`).

| Key | Kiểu (string) | Nguồn | Ghi chú |
|-----|---------------|-------|---------|
| `type` | `"call_cancel"` | cố định | |
| `callId` | `call_<ulid>` | event | UI callkit đóng theo id này (FR-006) |
| `reason` | `timeout/cancelled/ended/accepted_elsewhere/declined_elsewhere` | event | log/telemetry, không hiển thị |

## Trạng thái phía client (không bền vững)

`CallPushService` giữ trạng thái trong phiên xử lý push:

- **Chuông đang hiển thị**: ủy quyền cho `flutter_callkit_incoming` (`activeCalls()`) — không tự
  lưu; key là `callId`.
- **Dedupe theo callId** (FR-007): foreground bỏ qua FCM `call_*`; sự kiện Centrifugo tới khi
  callkit đang hiển thị → `endCall(callId)` (idempotent).

## Luồng trạng thái UI cuộc gọi native (map với state machine 017 — không đổi server)

```
FCM call_invite ──guard(at ≤ 60s)──guard(GET /api/calls/{id} == ringing)──▶ SHOW callkit
SHOW ──user Nghe──▶ mở app → POST /accept (017) → connect LiveKit → /call/:id
SHOW ──user Từ chối──▶ POST /decline (REST từ background) → callkit tự đóng
SHOW ──FCM call_cancel(callId)──▶ endCall(callId)
SHOW ──hết 60s (timeout hiển thị local)──▶ tự đóng (chốt chặn cuối, R6)
```
