# Data Model — 033 Gửi tin nhắn tin cậy

## Backend — không đổi lược đồ

Không có migration. Chống trùng dùng advisory lock theo giao dịch (research R1) trên cột sẵn có `messages.client_message_id` (varchar 64).

Thay đổi kiểu dữ liệu trong code:

```java
// MessageService
public record Persisted(MessageEntity message, MessageEntity parent, boolean replayed) {}
```

- `replayed = true` khi `(senderId, clientMessageId)` đã có tin trong cửa sổ 7 ngày → caller KHÔNG phát side-effect (FR-024).

## Client — hàng đợi gửi (Hive, theo tài khoản)

### OutboxEntry — box `message_outbox_<userId>`, key = `clientMessageId`

| Trường | Kiểu | Ghi chú |
|--------|------|---------|
| `clientMessageId` | String | Sinh 1 lần khi soạn, ≤ 64 ký tự, dùng cho mọi lần gửi lại |
| `accountId` | String | Tài khoản soạn tin (FR-005) |
| `target` | `OutboxTarget` | `{kind: dm \| room \| self, conversationId}` — `conversationId` = peerId / roomId / `self`. Khoá hàng: `<kind>:<conversationId>` |
| `chatId` | String | Khoá cache tin nhắn của màn chat (`widget.peerId`) |
| `sequence` | int | Tăng đơn điệu theo tài khoản; quyết định thứ tự gửi & hiển thị |
| `createdAt` | int (epoch ms) | Lúc soạn — dùng làm `ts` hiển thị tạm |
| `windowStartedAt` | int (epoch ms) | Mốc tính hạn 24h; đặt lại khi Gửi lại (FR-016) |
| `state` | `OutboxEntryState` | xem máy trạng thái |
| `attempts` | int | Số lần đã thử trong cửa sổ hiện tại |
| `nextAttemptAt` | int? | Epoch ms; `null` = thử ngay khi tới lượt |
| `failureCode` | String? | Mã lỗi (`ApiException.code`, `EXPIRED`, `LOCAL_FILE_MISSING`) |
| `failureMessage` | String? | Lý do hiển thị cho người dùng |
| `payload` | `OutboxPayload` | Nội dung gửi, xem dưới |

### OutboxPayload

| Trường | Kiểu | Ghi chú |
|--------|------|---------|
| `text` | String | Có thể rỗng |
| `replyToMessageId` | String? | |
| `sticker` | `Sticker`? | Giữ cả object (không chỉ id) để bong bóng chờ vẽ được sticker; gửi dùng `sticker.id` |
| `contact` | `ContactRef`? | JSON như model hiện có |
| `location` | `LocationRef`? | |
| `mentionedUserIds` | List<String> | Chỉ nhóm |
| `mentionsAll` | bool | Chỉ nhóm |
| `attachment` | `Attachment`? | Đã có trên server (id != null) — ghi vào sau khi upload xong để không upload lại (FR-022) |
| `pendingFile` | `PendingFile`? | Tệp chưa upload |
| `gifSlug` | String? | GIF chưa import |

Ràng buộc: đúng một nhóm nội dung như luật server (`text` chỉ đi kèm tệp). Khi `attachment != null` thì `pendingFile` và `gifSlug` bị bỏ qua.

### PendingFile

| Trường | Kiểu | Ghi chú |
|--------|------|---------|
| `blobKey` | String | Key trong LazyBox `message_outbox_blobs_<userId>` (= `clientMessageId`) |
| `name` | String | |
| `mime` | String | |
| `size` | int | ≤ 50 MB (giới hạn picker hiện có) |
| `durationMs` | int? | |
| `width`, `height` | int? | Ảnh — để bong bóng giữ đúng khung khi chờ |

Bytes ghi vào LazyBox trước khi `enqueue` trả về. Ghi thất bại (hết hạn mức trình duyệt) → giữ bytes trong RAM, mục vẫn gửi được trong phiên; mở lại app mà thiếu bytes → `failed` với `LOCAL_FILE_MISSING` (FR-021). Blob bị xoá khi mục `delivered` hoặc bị xoá (FR-019).

### Máy trạng thái `OutboxEntryState`

```
            enqueue
               │
               ▼
          ┌─────────┐  tới lượt   ┌──────────┐  thành công  ┌───────────┐
          │ queued  │────────────▶│ sending  │─────────────▶│ delivered │ → xoá mục + blob,
          └─────────┘             └──────────┘              └───────────┘   phát OutboxDelivery
             ▲   ▲                  │      │
 hết backoff │   │ trigger          │      │ lỗi vĩnh viễn / quá 24h
 hoặc trigger│   │                  │      ▼
          ┌──────────┐ lỗi tạm thời │   ┌────────┐  Gửi lại (reset attempts,
          │ waiting  │◀─────────────┘   │ failed │─ windowStartedAt, sequence mới) ─▶ queued
          └──────────┘                  └────────┘
     Xoá (người dùng) ở queued/waiting/failed → xoá mục + blob
     Xoá ở sending → cờ cancelRequested: thành công thì vẫn delivered; lỗi thì xoá
```

- `sending` chỉ tồn tại trong RAM của vòng gửi. Lúc khởi động, mục đọc lên ở `sending` được coi là `queued` (FR-004).
- Mở app: mục `queued`/`waiting` có `now - windowStartedAt > 24h` → `failed` với `EXPIRED`.
- Ánh xạ sang UI: `queued`/`waiting`/`sending` → `MessageStatus.sending`; `failed` → `MessageStatus.failed`.

### Sự kiện công bố cho UI

- `OutboxSnapshot` (state của `messageOutboxProvider`): `Map<String conversationKey, List<OutboxEntry>>` đã sắp theo `sequence` + `Map<String clientMessageId, double> uploadProgress`.
- `Stream<OutboxDelivery>`: `{clientMessageId, chatId, conversationKey, ChatMessage delivered}` — màn chat thay bản tạm bằng tin thật.

### Thứ tự hiển thị (FR-028)

`compareTimelineOrder(a, b)`:
1. Tin `status == sent` trước tin chưa gửi.
2. Hai tin đã gửi: theo `ts`.
3. Hai tin chưa gửi: theo `ts`, với `ts` tạm của bong bóng = `windowStartedAt` — gán cùng lúc với `sequence` (lúc soạn hoặc bấm Gửi lại) nên cùng chiều với thứ tự gửi; hoà thì so `clientMessageId`.
