# Contracts: Call push (FCM) + endpoint trạng thái cuộc gọi

**Feature**: 018-call-background-ring | **Date**: 2026-07-17

## 1. FCM data message — `call_invite`

Gửi bởi `CallPushHandler` khi outbox dispatch sự kiện `call.invite` (kênh `system:{userId}`).
Data-only (không notification block), `AndroidConfig.Priority.HIGH`.

```json
{
  "type": "call_invite",
  "callId": "call_01KXQGRYN5YHY54KQBMPP7ZNFQ",
  "conversationId": "c_57172061bb5442be",
  "isRoom": "false",
  "mediaType": "audio",
  "callerName": "An Nguyễn",
  "callerAvatarUrl": "https://…/avatar/med.webp",
  "conversationName": "Team Dev",
  "at": "1784275721931",
  "badge": "3"
}
```

- `badge` do `PushNotificationService` tự đính (hạ tầng sẵn có) — client call bỏ qua.
- `callerAvatarUrl` optional (user không có avatar). Thiếu khoá này thì client hiện
  ảnh mặc định `assets/default_avatar.png` chứ không để trống ô avatar.
- `conversationName` CHỈ có với cuộc gọi nhóm (`isRoom = "true"`). Bắt buộc phải đi kèm
  push: khi app chạy nền, UI cuộc gọi native dựng từ payload này và không đọc được danh
  sách hội thoại, nên thiếu nó thì người nhận không biết mình được gọi vào nhóm nào.
  Cũng là nguồn duy nhất cho khách được mời vào cuộc gọi mà không phải thành viên nhóm.
- KHÔNG kèm `title`/`body` → không có notification block; app tự vẽ UI callkit.

## 2. FCM data message — `call_cancel`

Gửi khi outbox dispatch `call.ring.stop`.

```json
{
  "type": "call_cancel",
  "callId": "call_01KXQGRYN5YHY54KQBMPP7ZNFQ",
  "reason": "cancelled"
}
```

`reason` ∈ `timeout | cancelled | ended | accepted_elsewhere | declined_elsewhere`
(đúng tập giá trị `call.ring.stop` của 017 — contracts/realtime-events.md).

## 3. Hành vi client (Android)

| Trạng thái app | `call_invite` | `call_cancel` |
|----------------|---------------|---------------|
| Killed / background (FCM background handler) | Guard R3 (at ≤ 60s, `GET /api/calls/{id}` = ringing) → `showCallkitIncoming` (timeout hiển thị 60s, ringtone hệ thống) | `endCall(callId)` |
| Foreground (`FirebaseMessaging.onMessage`) | Bỏ qua — Centrifugo `call.invite` (overlay 017) là nguồn duy nhất (FR-007) | Bỏ qua (Centrifugo `call.ring.stop` xử lý) |

Sự kiện callkit:

| Sự kiện | Hành vi |
|--------|---------|
| `ACTION_CALL_ACCEPT` | Mở app (launch intent) → `CallController.acceptFromPush(callId)`: `POST /api/calls/{id}/accept` → connect LiveKit → push `/call/:id`. Call đã kết thúc (410) → toast "Cuộc gọi đã kết thúc" |
| `ACTION_CALL_DECLINE` | `POST /api/calls/{id}/decline` trực tiếp từ background isolate (JWT từ secure storage). Lỗi mạng → vẫn đóng UI local (server sẽ timeout theo FR-005/017) |
| `ACTION_CALL_TIMEOUT` | Không gọi API — server tự chốt missed (job 017); chỉ log |

## 4. Endpoint mới — `GET /api/calls/{id}`

Bổ sung vào Call API (017, `contracts/call-api.yaml`). Đọc trạng thái, KHÔNG cấp join token.

**Auth**: Bearer JWT app. **Quyền**: thành viên hội thoại chứa cuộc gọi (FR-017 của 017).

**Response 200**:

```json
{
  "id": "call_01KXQGRYN5YHY54KQBMPP7ZNFQ",
  "conversationId": "c_57172061bb5442be",
  "status": "ringing",
  "mediaType": "audio",
  "initiatorId": "u_3ad91c45f4a2",
  "outcome": null,
  "participantCount": 1
}
```

`status` ∈ `ringing | active | ended`; `outcome` chỉ khác null khi `ended`
(tập giá trị theo data-model 017).

**Lỗi**:

| Status | error | Khi nào |
|--------|-------|---------|
| 401 | UNAUTHORIZED | thiếu/sai JWT |
| 403 | NOT_A_MEMBER | không phải thành viên hội thoại của cuộc gọi |
| 404 | NOT_FOUND | callId không tồn tại |

Lưu ý: khác `GET /api/calls/active?conversationId=…` (017) — endpoint này tra theo callId và
trả cả call đã `ended` (client cần biết "đã kết thúc" để không đổ chuông, không phải 404).

## 5. iOS — push VoIP (PushKit) + CallKit

Bổ sung 2026-10-05, sau khi có tài khoản Apple Developer. Mục 1–3 vẫn đúng cho Android và
vẫn được gửi tới iPhone qua FCM; mục này là phần iPhone cần THÊM để đổ chuông khi app đã tắt.

### 5.1. Push VoIP — chỉ cho `call.invite`

Gửi bởi `CallPushHandler` → `VoipPushService` → `ApnsVoipClient`, thẳng tới APNs (FCM không
chuyển được push VoIP). Tới mọi `device_tokens.voip_token` của người được mời.

Header: `apns-push-type: voip`, `apns-topic: <bundle id>.voip`, `apns-priority: 10`,
`apns-expiration` = `at` + `app.call.ring-timeout-seconds`.

```json
{
  "aps": {},
  "type": "call_invite",
  "callId": "call_01KXQGRYN5YHY54KQBMPP7ZNFQ",
  "callUuid": "019f6f0c-7aa5-f47c-4926-eba5ac7fd5f7",
  "conversationId": "c_57172061bb5442be",
  "isRoom": "false",
  "mediaType": "audio",
  "callerName": "An Nguyễn",
  "callerAvatarUrl": "https://…/avatar/med.webp",
  "conversationName": "Team Dev",
  "at": "1784275721931"
}
```

- `callUuid` CHỈ có trong push VoIP. CallKit chỉ nhận UUID; đây là 128 bit của ULID trong
  `callId` viết dưới dạng UUID (`CallKitUuid.java`). App suy ngược lại `callId` bằng đúng
  phép đổi đó (`callkit_call_id.dart`) — hai bên phải khớp nhau.
- **`call.ring.stop` KHÔNG đi kênh VoIP.** iOS buộc mỗi push VoIP phải hiện một cuộc gọi
  đến, nên hủy chuông bằng VoIP sẽ làm máy nháy thêm một cuộc gọi ma. Lệnh hủy đi bằng push
  FCM mục 2 (kèm `content-available` để app đang chạy nền nhận được), bằng sự kiện
  Centrifugo, và app tự hỏi `GET /api/calls/{id}` mỗi 2 giây trong lúc đổ chuông.

### 5.2. Hành vi client (iOS)

| Bước | Hành vi |
|------|---------|
| Nhận push VoIP (mọi trạng thái app, kể cả đã tắt) | `VoipPushHandler.swift` báo CallKit ngay. Payload hỏng hoặc `at` quá `ringTimeout` → vẫn báo một cuộc gọi rồi kết thúc luôn (iOS chấm dứt app nếu một push VoIP không dẫn tới cuộc gọi nào) |
| App đang mở, `call.invite` tới qua Centrifugo | Lớp phủ trong app nhường cho CallKit: chờ tối đa 1,5 giây cho push VoIP; không thấy thì mới tự đổ chuông. Máy chủ chưa cấu hình APNs (`voipPushEnabled = false`) → đổ chuông ngay như cũ |
| Bấm Nghe trên CallKit | `acceptFromPush(callId)` như Android — chạy được cả khi app ở nền, không cần mở app |
| Bấm Từ chối trên CallKit | `POST /api/calls/{id}/decline` |
| Cúp máy / tắt tiếng trên màn hình CallKit | App rời cuộc gọi / tắt micro theo |
| `call.ring.stop` tới máy vừa bấm nghe | Bỏ qua — trên iOS kết thúc cuộc gọi CallKit là cắt tiếng cuộc đang đàm thoại |
