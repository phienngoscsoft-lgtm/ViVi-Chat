# Tích hợp Centrifugo

## Tài liệu chính thức
- https://centrifugal.dev/docs/getting-started/introduction
- https://centrifugal.dev/docs/server/channel_token_auth
- Dart client: https://pub.dev/packages/centrifuge

## Cấu hình hiện tại (`centrifugo-config/config.json`)

- HMAC secret cho JWT kết nối: `hmac_secret_key`.
- API key cho HTTP API (server-to-server): `http_api.key`.
- Admin UI: bật, password `admin123` (chỉ dev).
- Namespace `chat`: presence + join/leave + history 100/24h + force_recovery.
- Namespace `chat` đặt `allow_publish_for_client: false` — chỉ backend publish (giai đoạn 1). Namespace mặc định (kênh demo/test) vẫn `true` cho tiện debug; nên `false` ở production.

## JWT kết nối (server tạo, client dùng)

- Backend tạo JWT HS256 với secret = `centrifugo.hmac_secret_key`.
- Claims tối thiểu: `sub` = userId, `exp`.
- Hiện tại `CentrifugoJwtService` đang dùng đúng pattern này.

## Ngắt kết nối khi thu hồi phiên (server-side)

Khoá tài khoản, đổi hoặc đặt lại mật khẩu → `SessionRevoker` gọi `CentrifugoClient.disconnect(userId)` (Server API `disconnect`) với **mã 3014** ("trạng thái kết nối hết hiệu lực").

Vì sao đúng mã 3014 (xem `centrifuge-dart` 0.20, `client.dart` / `transport.dart`):

| Dải mã | Client làm gì | Hệ quả |
|---|---|---|
| < 3500 (trừ 3014), 4000–4499 | Tự nối lại bằng **token đang cache** (sống 24h) | Socket của máy bị thu hồi sống lại ngay — mã 4001 dùng trước đây rơi vào đây |
| 3500–3999, 4500–4999 | Dừng hẳn, không nối lại | Chặn được máy bị thu hồi, nhưng máy vừa tự đổi mật khẩu cũng mất realtime |
| **3014** | Bỏ token cache (kết nối + từng kênh) rồi nối lại → gọi `getToken` | Máy bị thu hồi nhận 403 từ `/api/centrifugo/token` → màn "phiên đã kết thúc"; máy vừa đổi mật khẩu xin được token mới và nối lại êm |

Khe hở còn lại: máy **đang offline** lúc thu hồi không nhận được lệnh ngắt; khi có mạng lại, nó nối lại bằng token cache cho tới lần gọi API kế tiếp (thường ngay khi app đồng bộ lại) hoặc tới khi token kết nối hết hạn.

## Publish từ backend (server-side)

- Backend gọi `POST {api-url}/api/publish` với header `X-API-Key: ...`.
- Body:
  ```json
  { "channel": "chat:dm:u1_u2", "data": { ... } }
  ```
- Đã có `CentrifugoClient.publish(channel, data)`.

### Payload event tin nhắn (mở rộng feature 008/009/011)

`type = "message"` cho mọi loại; `contentType` quyết định client render widget nào.

```json
{
  "type": "message",
  "contentType": "text" | "image" | "video" | "file" | "sticker" | "contact",
  "id": "m_xxx",
  "from": "u_alice",
  "to": "u_bob",
  "text": "hello",         // null khi không phải text
  "attachment": {...},     // null khi không phải image/video/file
  "sticker": {              // null khi không phải sticker — feature 011
    "id": "st_aaa",
    "url": "http://.../01.png",
    "mime": "image/png",
    "width": 256,
    "height": 256
  },
  "contact": {              // null khi không phải contact — feature 012
    "userId": "u_charlie",
    "username": "charlie",
    "displayName": "Charlie",
    "avatarUrl": "http://cdn/avatar.png"  // optional, nullable
  },
  "ts": 1718000000000,
  "clientMessageId": "...",
  "reactions": [...],
  "isRecalled": false,
  "isForwarded": false,
  "isBookmarked": false,
  "replyTo": null
}
```

Server JOIN `stickers` table khi serialize → client KHÔNG cần round-trip thêm. Khi sticker đã hard-delete (admin xoá row), `sticker = null` ở response → client render fallback placeholder.

### Sự kiện tương tác trong cuộc gọi (feature 022 — poll/Q&A)

Phát qua Outbox tới `system:{userId}` của **từng participant** cuộc gọi (tái dùng cơ chế
`call.status`), nên khách được mời — không sub kênh hội thoại — vẫn nhận. Envelope
versioned, giao hàng reliable (khác reaction/giơ tay đi qua LiveKit data channel lossy):

```json
{ "v": 1, "type": "call.poll.opened", "callId": "call_...", "ts": 1700000000, "payload": { } }
```

`type`: `call.poll.opened` / `call.poll.results` / `call.poll.closed` / `call.qa.created`
/ `call.qa.updated`. Client khử trùng theo `payload.id`. Chi tiết payload:
[specs/022-call-polls-qa/contracts/realtime-events.md](../specs/022-call-polls-qa/contracts/realtime-events.md).

### Sự kiện đổi tên hiển thị (`profile.updated`)

Phát tới `system:{receiverId}` của **từng người** có hội thoại chung với người vừa đổi
tên (kể cả chính họ — đa thiết bị), theo đúng khuôn `avatar.updated` của feature 015:

```json
{ "type": "profile.updated", "id": "u001", "displayName": "Phiên NV", "at": 1700000000000 }
```

`displayName` là tên mà **chính người nhận** nhìn thấy: ai đã đặt biệt danh cho người
này thì payload mang biệt danh đó, nên client ghi đè thẳng mà không sợ tên mới đè lên
biệt danh. Client cập nhật danh sách hội thoại (kèm cache đĩa), danh sách thành viên và
tên người gửi trên bubble.

Cùng lúc, backend làm mới các bản sao đã denormalized của tên (xem
`user/DisplayNameChangePropagator`): tên người gửi trong khối trích dẫn
(`messages.reply_to_sender_name`) và tên các nhóm chưa đặt tên
(`conversations.name` khi `name_is_auto = true`, kèm phát `room.updated`).

Tin nhắn hệ thống thì không cần lan tin: nó lưu người liên quan dạng tham chiếu
`<@userId>` và server dịch sang tên hiện tại ở đường đọc.

## Đặt tên kênh

| Loại | Format | Ví dụ |
|------|--------|-------|
| DM | `chat:dm:{minId}_{maxId}` | `chat:dm:u001_u002` |
| Room | `chat:room:{roomId}` | `chat:room:r_abc123` |
| **System cho 1 user** (feature 004 mở rộng) | `system:{userId}` | `system:u001` |
| **Typing DM** (feature 004) | `typing:dm:{minId}_{maxId}` | `typing:dm:u001_u002` |

> Tách typing/read-receipt ra **namespace riêng** để không "ô nhiễm" history của kênh chính + tắt recovery + tắt presence.

## Permission

Cấu hình thật nằm ở `centrifugo-config/config.json` (prod mount thẳng file này).
Tóm tắt các cờ quyền phía **client** — mọi namespace đều giống nhau:

| Cờ | Giá trị | Vì sao |
|----|---------|--------|
| `allow_subscribe_for_client` | `false` | Client chỉ subscribe được bằng **subscription token** do backend cấp (`GET /api/centrifugo/subscribe-token`) sau khi kiểm membership. |
| `allow_publish_for_client` | `false` | Chỉ backend publish (qua HTTP API). |
| `allow_history_for_client` | `false` | Xem cảnh báo bên dưới. |
| `allow_presence_for_client` | `false` | Như trên — presence của kênh riêng lộ ai đang ở trong DM/nhóm. |

> **Không bật lại `allow_history_for_client` / `allow_presence_for_client`.** Hai
> cờ này KHÔNG đi qua subscription token: bật lên thì bất kỳ ai có connection
> token hợp lệ đều gọi được `history`/`presence` của kênh riêng dù subscribe bị
> từ chối (code 103) — đã tái hiện trên Centrifugo v6.9.6 (rà soát 2026-09-23).
> Client hiện không gọi hai API này. Nếu sau này cần, dùng
> `allow_history_for_subscriber` (chỉ người đã subscribe) và nhớ rằng history
> của nhóm vẫn chứa tin trước mốc tham gia (Feature 029 FR-018).

Recovery khi reconnect (`force_recovery: true` ở namespace `chat`) **không** phụ
thuộc hai cờ trên: nó chạy trong lệnh subscribe nên đã được subscription token
bảo vệ. Đã kiểm chứng: tắt `allow_history_for_client` thì thành viên vẫn khôi phục
đủ tin lỡ khi subscribe lại với `recover: true`.

Namespace `typing` và `system` giữ `history_size: 0`, `force_recovery: false` —
không lưu và không replay tín hiệu cũ.

## Flutter client (gợi ý)

```dart
final client = Client(
  'ws://localhost:8000/connection/websocket',
  ClientConfig(token: jwtCentrifugo),
);
await client.connect();

final sub = await client.newSubscription('chat:dm:u001_u002');
sub.publication.listen((event) {
  final data = jsonDecode(utf8.decode(event.data));
  // hiển thị tin nhắn
});
await sub.subscribe();
```

## History recovery

- Khi reconnect, client gửi offset → Centrifugo trả các message bị miss.
- Đã bật `force_recovery: true` cho namespace `chat`.
- Nếu mất quá lâu vượt `history_ttl`, fallback gọi REST `/api/chat/dm/{peer}/messages` để load.

## Lưu ý production

- Secret/API key đọc từ env, không commit:
  ```jsonc
  "client": { "token": { "hmac_secret_key": "${CENTRIFUGO_HMAC_SECRET}" } },
  "http_api": { "key": "${CENTRIFUGO_API_KEY}" }
  ```
- Bật TLS (wss://), đặt sau reverse proxy (Nginx/Caddy).
- Engine Redis cluster khi scale > 1 node.
- Tắt admin trên production hoặc giới hạn IP.
