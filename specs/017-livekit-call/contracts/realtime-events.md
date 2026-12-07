# Contract sự kiện realtime — 017-livekit-call

Mọi sự kiện đi qua Centrifugo, backend publish qua `OutboxService.saveEvent` (thứ tự
đảm bảo) hoặc `publishFireAndForget` (sự kiện ephemeral). Client parse trong
`CentrifugoService._parseEvent` theo trường `type` — đúng cơ chế hiện có.

## Kênh sử dụng

| Kênh | Sự kiện | Ghi chú |
|---|---|---|
| `system:<userId>` | `call.invite`, `call.ring.stop` | đổ chuông cá nhân — mọi thiết bị của user đều nhận (FR-021), khuôn `message.notify` |
| `chat:room:<id>` / `chat:dm:<dmKey>` | `call.status`, message `contentType=call` | banner cuộc gọi đang diễn ra + tin nhắn lịch sử |

Không tạo namespace kênh mới → không cần sửa `CentrifugoTokenController` authorization.

## Sự kiện

### `call.invite` — mời gọi (đổ chuông)

Kênh: `system:<userId>` của từng thành viên được mời (không gửi cho người bận —
họ được đánh dấu missed). Ephemeral (fire-and-forget).

```json
{
  "type": "call.invite",
  "callId": "call_01J8...",
  "conversationId": "c_01J8...",
  "isRoom": true,
  "mediaType": "video",
  "initiator": { "id": "u_01H...", "displayName": "Phiên", "avatarUrl": "..." },
  "ts": "2026-07-17T10:00:00Z"
}
```

Client: hiện `IncomingCallOverlay` + chuông. Overlay tự đóng sau 60s không có
`call.ring.stop` (phòng backend chết giữa chừng — chống "chuông ma" phía client).

### `call.ring.stop` — dừng đổ chuông trên các thiết bị còn lại

Kênh: `system:<userId>` của người được mời. Bắn khi: user này accept/decline ở một
thiết bị khác, initiator cancel, timeout, hoặc call kết thúc.

```json
{ "type": "call.ring.stop", "callId": "call_01J8...",
  "reason": "accepted_elsewhere | declined_elsewhere | cancelled | timeout | ended" }
```

Client: đóng overlay nếu đang hiển thị đúng `callId`.

### `call.status` — trạng thái cuộc gọi của conversation (banner)

Kênh: `chat:room:<id>` / `chat:dm:<dmKey>`. Bắn khi call chuyển trạng thái hoặc số
người thay đổi.

```json
{
  "type": "call.status",
  "callId": "call_01J8...",
  "status": "ringing | active | ended",
  "mediaType": "video",
  "participantCount": 3,
  "participantIds": ["u_01H...", "u_01K..."]
}
```

Client: `status != ended` → hiện `CallBanner` trong chat screen (nút "Tham gia");
`ended` → ẩn banner. Người trong cuộc gọi dùng nó cập nhật lưới participant
(kết hợp sự kiện participant của LiveKit SDK — SDK là nguồn chính khi đã ở trong room).

### Tin nhắn cuộc gọi — dùng event `message` hiện có

Khi call kết thúc, backend chèn message `contentType: "call"` → client nhận qua
`ChatMessageEvent` sẵn có, thêm nhánh render `message_bubble_call.dart` và nhãn
preview "tin cuối" (ví dụ "[Cuộc gọi]"). Payload = `MessagePayload` + field mới:

```json
{
  "type": "message",
  "contentType": "call",
  "text": "Cuộc gọi video · 4:32",
  "call": {
    "callId": "call_01J8...",
    "mediaType": "video",
    "outcome": "completed",
    "durationSeconds": 272,
    "initiatorId": "u_01H..."
  }
}
```

## Mapping client (`ChatEvent` mới trong `centrifugo_service.dart`)

| `type` | `ChatEvent` subclass | Xử lý ở `global_chat_listener.dart` |
|---|---|---|
| `call.invite` | `CallInviteEvent` | mở `IncomingCallOverlay` (nếu không bận) |
| `call.ring.stop` | `CallRingStopEvent` | đóng overlay theo callId |
| `call.status` | `CallStatusEvent` | cập nhật provider banner + call controller |
| (message `contentType=call`) | `ChatMessageEvent` (sẵn có) | pipeline message thường |

## Bất biến (invariants)

1. Mỗi cuộc gọi kết thúc sinh **đúng một** tin nhắn `call` (SC-004) — backend guard
   bằng `calls.message_id`.
2. `call.ring.stop` luôn được bắn tới mọi user đã nhận `call.invite` khi chuông không
   còn ý nghĩa — không thiết bị nào kẹt chuông quá 60s kể cả khi mất sự kiện (client
   tự timeout).
3. Client không bao giờ tự quyết định outcome — chỉ render theo backend.
4. Token LiveKit chỉ lấy được qua `POST /api/calls` hoặc `/accept` — không có
   endpoint cấp token tùy ý theo tên room (FR-017).
