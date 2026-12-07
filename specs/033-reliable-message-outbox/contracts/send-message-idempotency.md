# Contract: gửi tin nhắn idempotent theo `clientMessageId`

**Feature**: 033-reliable-message-outbox

Áp dụng cho 3 endpoint gửi tin (cùng DTO `DmDtos.SendMessageRequest`):

| Endpoint | Hội thoại |
|----------|-----------|
| `POST /api/chat/dm/{peerId}/messages` | 1-1 |
| `POST /api/rooms/{roomId}/messages` | Nhóm |
| `POST /api/me/documents/messages` | My Documents |

Hình dạng request/response **không đổi** — client cũ không bị ảnh hưởng.

## Request

```json
{
  "text": "hi",
  "clientMessageId": "c_01J8Z3K4...",
  "replyToMessageId": null,
  "attachment": { "attachmentId": "a_..." },
  "stickerId": null,
  "contact": null,
  "location": null,
  "mentionedUserIds": [],
  "mentionsAll": false
}
```

- `clientMessageId`: tuỳ chọn (giữ tương thích), **≤ 64 ký tự** (mới thêm validation — trước đây chuỗi dài hơn làm lỗi 500 ở DB). Vượt → `400 VALIDATION_FAILED`.
- Client hàng đợi (feature này) LUÔN gửi `clientMessageId` và dùng lại đúng giá trị đó cho mọi lần gửi lại.

## Bảo đảm của server

Với cùng `(người gửi, clientMessageId)` trong cửa sổ **7 ngày**:

1. **Tối đa một tin được lưu** — kể cả khi nhiều request tới đồng thời (FR-023).
2. **Mọi request trùng nhận `200` với đúng tin đã lưu** (cùng `id`, `ts`, nội dung). Client không cần phân biệt lần đầu hay lần lặp.
3. **Request trùng không sinh side-effect**: không publish lại lên kênh chat, không `message.notify` / `conversation.joined`, không push, không tạo lại link preview, không ghi lại mục dung lượng My Documents (FR-024).
4. Nội dung request trùng **bị bỏ qua** — server trả tin đã lưu, không so khớp hay cập nhật.
5. Kiểm tra quyền (thành viên nhóm, quyền gửi, chặn) vẫn chạy **trước** bước chống trùng như hiện nay. Nếu người gửi đã mất quyền, request trùng nhận `403` dù tin gốc đã lưu — client hàng đợi coi đây là lỗi vĩnh viễn; tin gốc vẫn tồn tại và sẽ hiện lại khi đồng bộ lịch sử.

`clientMessageId` giống nhau giữa **hai người gửi khác nhau** không liên quan tới nhau.

## Mã lỗi client dùng để phân loại

| Status | Ví dụ `error` | Client hàng đợi |
|--------|---------------|-----------------|
| `400` | `VALIDATION_FAILED`, `EMPTY_MESSAGE`, `CONFLICTING_FIELDS`, `INVALID_CONTACT` | Lỗi vĩnh viễn |
| `401` | `UNAUTHORIZED` (sau khi client đã thử làm mới token) | Tạm thời — chờ phiên hợp lệ |
| `403` | `FORBIDDEN`, chặn / không có quyền gửi | Lỗi vĩnh viễn |
| `404` | hội thoại / tệp đính kèm không tồn tại | Lỗi vĩnh viễn |
| `408`, `425`, `429` | | Tạm thời |
| `5xx` | | Tạm thời |
| Không có phản hồi (timeout, socket) | | Tạm thời |

## Upload tệp (không đổi endpoint)

`POST /api/attachments/presign` rồi `PUT` lên URL presign. Lỗi phân loại cùng bảng trên; `PUT` lỗi `403` do chữ ký presign hết hạn được coi là **tạm thời** và lần thử sau xin presign mới.
