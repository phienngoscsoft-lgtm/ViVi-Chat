# Contract — Envelope sự kiện tức thời trong cuộc gọi

**Feature**: 021-call-in-call-interactions | **Version**: 1

Đây là "interface contract" duy nhất của feature: định dạng gói tin trao đổi giữa các client qua **LiveKit data channel** (`publishData` / `DataReceivedEvent`). Không có REST/gRPC contract — feature không chạm backend.

## Kênh truyền

- **Gửi**: `room.localParticipant.publishData(bytes, reliable: <bool>)`.
- **Nhận**: `EventsListener<RoomEvent>.on<DataReceivedEvent>((e) => decode(e.data))`.
- **Phạm vi**: mọi participant trong cùng room (không nhắm đích riêng ở đợt này).

## Định dạng byte

`bytes = utf8.encode(jsonEncode(envelope))`. Envelope là một JSON object:

```jsonc
{
  "v": 1,                 // int — phiên bản envelope; client bỏ qua nếu không hỗ trợ
  "type": "reaction",     // string enum — "reaction" | "hand" (mở rộng sau)
  "from": "user-123",     // string — identity người gửi (= userId)
  "ts": 1700000000000,    // int — epoch millis
  "payload": { }          // object — tuỳ type
}
```

## Các loại sự kiện (v1)

### `reaction` — thả emoji (lossy)

- **Reliability**: `reliable: false` (được phép mất — FR-003).
- **Payload**:
  ```json
  { "emoji": "👍" }
  ```
- **Hành vi nhận**: hiện emoji bay lên ~2s trên ô của `from` ở mọi máy (FR-007). Nếu `from` không còn trong phòng → bỏ qua (FR-005).

### `hand` — giơ/hạ tay (reliable)

- **Reliability**: `reliable: true` (không được mất — FR-003).
- **Payload**:
  ```json
  { "raised": true }
  ```
- **Hành vi nhận**: `raised:true` → thêm `from` vào danh sách giơ tay (badge ✋ + panel); `raised:false` → xoá (FR-010/011).

## Quy tắc tương thích & phòng thủ (BẮT BUỘC)

Client nhận PHẢI xử lý an toàn (FR-002/004):

1. `v` khác phiên bản hỗ trợ → **bỏ qua** gói (forward-compatible: cho phép phát thêm loại mới trong tương lai mà client cũ không vỡ).
2. `type` không nằm trong tập đã biết → **bỏ qua**.
3. Thiếu field bắt buộc (`v`/`type`/`from`/`ts`/`payload`) hoặc JSON hỏng → **bỏ qua**.
4. Payload sai hình dạng cho `type` (ví dụ `reaction` thiếu `emoji`) → **bỏ qua** sự kiện đó.
5. `from` không khớp participant nào đang trong phòng → **bỏ qua** (không tạo ô "ma").

Bỏ qua = không throw, không log ồn, không làm gián đoạn cuộc gọi.

## Mở rộng tương lai (ngoài phạm vi đợt này)

`type` mới cho Poll/Q&A (GĐ3) sẽ **thêm** vào enum, giữ nguyên khung envelope (`v/type/from/ts/payload`). Client v1 tự bỏ qua type chưa biết theo quy tắc (2) → không cần đổi contract cũ (Open/Closed).

## Ví dụ round-trip (dùng cho unit test)

| Tình huống | Input decode | Kỳ vọng |
|---|---|---|
| reaction hợp lệ | `{"v":1,"type":"reaction","from":"u1","ts":1,"payload":{"emoji":"👍"}}` | `CallDataEvent(reaction, u1, emoji=👍)` |
| hand hợp lệ | `{"v":1,"type":"hand","from":"u2","ts":2,"payload":{"raised":true}}` | `CallDataEvent(hand, u2, raised=true)` |
| phiên bản lạ | `{"v":99,"type":"reaction",...}` | `null` |
| type lạ | `{"v":1,"type":"poll_open",...}` | `null` (client v1) |
| thiếu field | `{"v":1,"type":"reaction","from":"u1"}` | `null` |
| JSON hỏng | `"{not json"` | `null` |
