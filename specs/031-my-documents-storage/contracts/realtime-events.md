# Contract realtime: sự kiện kho cá nhân — đợt 2

**Feature**: 031-my-documents-storage

Kênh: `chat:self:<userId>` (đã có từ đợt 1, `ChannelNames.self`). Mọi sự kiện đi qua **outbox** — lưu trong transaction, phát sau khi commit — cùng cách `message.recalled` đang làm, để không sinh sự kiện cho một thao tác bị rollback.

## `documents.items_removed`

Phát khi mục bị xoá, bất kể do người dùng bấm xoá hay do hết hạn.

```json
{
  "type": "documents.items_removed",
  "messageIds": ["m_01H...", "m_01H..."],
  "reason": "manual",
  "usedBytes": 51380224,
  "at": 1785283200000
}
```

| Trường | Ý nghĩa |
|---|---|
| `messageIds` | Các mục cần gỡ khỏi dòng thời gian và mọi tab đang mở |
| `reason` | `manual` (người dùng xoá) hoặc `expired` (hết hạn tự dọn) — client dùng để chọn thông báo hiển thị |
| `usedBytes` | Mức đã dùng sau thao tác; client cập nhật thanh dung lượng mà không cần gọi lại API |

Job hết hạn gom theo chủ kho: mỗi người nhận **một** sự kiện cho cả đợt dọn, không phải mỗi mục một sự kiện.

## `documents.item_kept`

Phát khi một mục lưu tạm được chuyển sang dài hạn (FR-013), để thiết bị khác gỡ nhãn "còn N ngày".

```json
{
  "type": "documents.item_kept",
  "messageId": "m_01H...",
  "usedBytes": 62914560,
  "at": 1785283200000
}
```

## Mở rộng payload tin nhắn trong kho

Tin nhắn thuộc kho — ở đường đọc lịch sử, các tab kho lưu trữ, và sự kiện tin mới — mang thêm hai trường **chỉ khi** hội thoại là kho cá nhân:

```json
{
  "storageClass": "TEMPORARY",
  "expiresAt": 1787875200000
}
```

Không có hai trường này (hoặc `storageClass = "PERMANENT"`) thì client không vẽ nhãn cảnh báo. Hội thoại 1-1 và nhóm **không bao giờ** có hai trường này (FR-028).
