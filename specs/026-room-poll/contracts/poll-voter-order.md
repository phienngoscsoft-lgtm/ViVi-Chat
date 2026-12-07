# Contract: Thứ tự `voterIds` trong payload bình chọn

**Feature**: 026-room-poll | **Trạng thái**: bổ sung đảm bảo cho hợp đồng đã tồn tại

Feature này **không thêm endpoint nào**. Nó siết một đảm bảo trên payload `PollRef` đang được trả về ở nhiều nơi.

## Phạm vi ảnh hưởng

`PollRef` xuất hiện trong cả bốn đường sau — tất cả đều được hưởng đảm bảo mới vì cùng đi qua `PollQueryService.buildRef`:

| Nơi | Đường dẫn |
|---|---|
| Tạo bình chọn | `POST /api/polls` → `MessagePayload.poll` |
| Bỏ phiếu | `POST /api/polls/{id}/vote` → `PollRef` |
| Đóng bình chọn | `POST /api/polls/{id}/close` → `PollRef` |
| Lịch sử tin nhắn | `GET /api/chat/rooms/{id}/messages`, DM tương ứng → `poll` của tin |
| Realtime | Sự kiện `poll.updated` trên kênh hội thoại |

## Đảm bảo mới

```
PollOptionRef.voterIds:
  sắp tăng dần theo (poll_votes.created_at, poll_votes.user_id)
```

Diễn giải cho client: **người bỏ phiếu trước đứng trước**. Khoá phụ `user_id` để hai phiếu ghi cùng thời điểm (một người chọn nhiều phương án trong cùng một request) vẫn cho ra thứ tự tất định.

## Bất biến client được phép dựa vào

1. Cùng một tập phiếu → cùng một thứ tự `voterIds`, ở mọi lần gọi và mọi đường dẫn nêu trên.
2. `voterIds.length == voteCount` (đã đúng từ trước, ghi lại vì FR-015a dựa vào).
3. `options` sắp theo `position` tăng dần (đã đúng từ trước, là khoá phụ khi bằng phiếu).

## Không thay đổi

- Hình dạng JSON: không thêm/bớt/đổi tên trường nào.
- Mã lỗi, quyền truy cập, giới hạn tần suất.
- Hành vi bỏ phiếu, đóng bình chọn.

Client cũ đang chạy không bị ảnh hưởng — chúng vốn không giả định gì về thứ tự.

## Kiểm chứng

`PollControllerIT`, `@Nested "Thứ tự người bỏ phiếu"`:

- Ba người bỏ phiếu theo thứ tự A → B → C cho cùng một phương án ⇒ `voterIds == [A, B, C]`.
- Gọi lại endpoint sau khi một người **khác** đổi phiếu ⇒ thứ tự ba người trên không đổi.
