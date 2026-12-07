# Research: Đổ chuông cuộc gọi khi app không mở (Android)

**Feature**: 018-call-background-ring | **Date**: 2026-07-17

## R1 — UI cuộc gọi đến native trên Android: `flutter_callkit_incoming`

**Decision**: Dùng package `flutter_callkit_incoming` để hiển thị màn hình cuộc gọi đến
(full-screen khi máy khóa, heads-up khi đang dùng máy), gọi từ FCM background handler.

**Rationale**:
- Cung cấp sẵn UI cuộc gọi kiểu hệ thống (avatar, tên, nút Nghe/Từ chối, chuông + rung),
  hoạt động từ background isolate mà không cần dựng cả Flutter app.
- Không dùng Telecom framework/ConnectionService "self-managed" — tránh toàn bộ độ phức tạp
  đăng ký PhoneAccount, phù hợp nguyên tắc IV (không over-engineer).
- Có event stream (`ACTION_CALL_ACCEPT` / `ACTION_CALL_DECLINE` / `ACTION_CALL_TIMEOUT`) +
  API `endCall`/`endAllCalls` để tắt chuông từ xa (FR-006) và `activeCalls()` để đọc trạng thái
  khi app mở lạnh từ nút Nghe.
- Hỗ trợ sẵn iOS CallKit — khi có tài khoản Apple Developer (giai đoạn sau) chỉ bổ sung
  đường push VoIP, không phải thay package.

**Alternatives considered**:
- `callkeep` (Telecom ConnectionService): nặng, yêu cầu PhoneAccount, nhiều issue với OEM;
  quá mức cần thiết cho app chat tự quản media.
- Tự vẽ notification full-screen intent thủ công: phải tự làm chuông/rung/2 action/lock-screen
  activity — chính là phần `flutter_callkit_incoming` đã đóng gói.

## R2 — Kênh gửi: tái dùng Outbox + `PushNotificationHandler`, không sửa vòng đời call

**Decision**: Thêm `CallPushHandler implements PushNotificationHandler` trong `chat/call/`,
`supports("call.invite")` và `supports("call.ring.stop")`. Sự kiện này 017 đã publish qua
`OutboxService` tới kênh `system:{userId}` — handler trích `userId` từ tên kênh rồi gọi
`PushNotificationService.sendPushNotification(userId, null, null, data)` (data-only, Android
priority HIGH sẵn có).

**Rationale**:
- FR-010: không đổi `CallLifecycleService` — nguồn sự thật vòng đời giữ nguyên; kênh push chỉ
  là consumer mới của sự kiện đã có (Open/Closed, nguyên tắc III).
- Outbox đảm bảo phát tin cậy (đúng lý do nó tồn tại); mọi nơi phát `call.invite`/`call.ring.stop`
  (create/cancel/decline/accept-nơi-khác/timeout/busy) tự động có push tương ứng — FR-001, FR-006
  phủ đủ mà không phải rà từng nhánh.
- `sendPushNotification` với title/body null đã là silent data push (không notification block),
  app tự vẽ UI — đúng khuôn Android data-only hiện dùng cho tin nhắn.

**Alternatives considered**:
- Gọi FCM trực tiếp từ `CallLifecycleService`: trộn media-plane với notification, lặp code
  gửi/prune token, mất bảo đảm outbox.
- Topic/broadcast FCM: không phù hợp — push nhắm đích theo user + thiết bị.

## R3 — Chống chuông ma khi push tới muộn (FR-003): guard 2 lớp

**Decision**: Trước khi hiển thị UI cuộc gọi từ push, background handler kiểm tra:
1. **Guard thời gian (offline được)**: bỏ qua nếu `now - at > ring-timeout (60s)` — `at` là
   epoch ms có sẵn trong payload `call.invite`.
2. **Guard trạng thái (authoritative)**: gọi `GET /api/calls/{id}` (endpoint mới, member-only);
   chỉ đổ chuông nếu call còn `ringing`. API lỗi/timeout ngắn (~2s) → vẫn đổ chuông (ưu tiên
   không nhỡ cuộc gọi thật; đã có guard thời gian chặn trường hợp quá cũ).

**Rationale**: push cancel có thể thất lạc; timestamp chặn được push "để dành" khi máy offline
lâu; API check chặn được push muộn vài chục giây khi call vừa bị hủy. Kết hợp cho SC-005 mà
không hy sinh SC-001.

**Alternatives considered**: chỉ dựa push cancel (mất gói là chuông ma vĩnh viễn — loại);
chỉ dựa timestamp (không bắt được hủy sớm trong cửa sổ 60s — không đạt SC-002 một mình).

## R4 — Nghe/Từ chối từ background isolate

**Decision**:
- **Từ chối**: gọi thẳng REST `POST /api/calls/{id}/decline` từ background isolate bằng
  `package:http` + JWT đọc từ `flutter_secure_storage` (helper `CallPushApi` trong
  `services/`, không dựng ProviderScope). Sau đó UI callkit tự đóng.
- **Nghe**: `flutter_callkit_incoming` mở app (launch intent). Khi app khởi động,
  `CallController` đọc `FlutterCallkitIncoming.activeCalls()` + lắng nghe event stream để biết
  callId vừa được nghe → chạy đúng luồng `accept` của 017 (REST accept → connect LiveKit →
  push `/call/:id`). Không nối media từ background isolate.

**Rationale**: decline là request nhẹ không cần app; accept cần media + UI nên bắt buộc mở app —
tái dùng nguyên luồng 017 (FR-004, FR-005). `flutter_secure_storage` đọc được từ background
isolate trên Android.

**Alternatives considered**: decline bằng cách chỉ tắt UI local (người gọi phải chờ hết 60s —
sai FR-005); accept tự động join trong background (không thể xin quyền micro, không có UI).

## R5 — Dedupe chuông khi app foreground (FR-007)

**Decision**: FCM `onMessage` (foreground) **bỏ qua** `type=call_invite`/`call_cancel` — khi app
mở, Centrifugo (`call.invite` → overlay 017) là nguồn duy nhất. Phòng hờ giao thoa trạng thái
(background handler vừa hiện callkit xong thì user mở app): khi `CallInviteEvent`/`CallRingStopEvent`
tới qua Centrifugo, `global_chat_listener` gọi `FlutterCallkitIncoming.endCall(callId)` để đóng
UI native nếu đang hiển thị (idempotent, no-op khi không có).

**Rationale**: một nguồn chuông theo trạng thái app, ranh giới rõ: foreground = overlay in-app,
background/killed = callkit native. Defensive end-call xử lý đúng cửa sổ giao thoa vài giây.

## R6 — Chuông, quyền và channel notification

**Decision**:
- Chuông native dùng ringtone mặc định hệ thống (`system_ringtone_default` của
  `flutter_callkit_incoming`) — nhất quán trải nghiệm cuộc gọi điện thoại, tôn trọng
  chế độ im lặng/DND (FR-002). File `call_ringtone.wav` trong app chỉ dùng cho overlay foreground.
- AndroidManifest thêm `USE_FULL_SCREEN_INTENT` (Android 14+ user có thể thu hồi — package tự
  degrade thành heads-up notification, thỏa FR-009); `POST_NOTIFICATIONS` đã xin từ hạ tầng
  notification hiện có.
- Timeout hiển thị của UI callkit đặt = `app.call.ring-timeout-seconds` (60s) — đồng bộ server,
  chống chuông kéo dài khi mất push cancel (chốt chặn thứ 3 sau R3).

**Alternatives considered**: nhúng ringtone app vào callkit (khác trải nghiệm cuộc gọi hệ thống,
không lợi ích rõ); xin quyền full-screen intent bằng dialog riêng ngay khi mở app (phiền — chỉ
hướng dẫn khi phát hiện bị thu hồi, FR-009).

## R7 — Endpoint mới `GET /api/calls/{id}`

**Decision**: Thêm vào `CallController` hiện có: trả `CallResponse` (status, outcome, mediaType,
participantCount) cho **thành viên hội thoại** của call (403 nếu không phải member, 404 nếu không
tồn tại). Không trả join token — chỉ đọc trạng thái.

**Rationale**: cần cho guard R3; cũng hữu ích cho reconcile khi app mở lại. Nhẹ, member-only,
không mở rộng attack surface (FR-017 của 017 áp dụng nguyên).
