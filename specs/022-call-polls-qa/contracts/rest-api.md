# Contract — REST API (Call Polls / Q&A)

Base: `/api/calls/{callId}`. Auth: Bearer JWT app token (như mọi endpoint hiện có). Lỗi theo envelope `common/ApiError` (xem `docs-app-chat/api.md`). `{callId}` phải là cuộc gọi tồn tại và đang active; người gọi phải là participant của call (trừ ghi chú riêng).

Ký hiệu quyền: **[host]** = chỉ `calls.initiator_id`; **[participant]** = mọi participant JOINED.

---

## Poll

### POST `/api/calls/{callId}/polls` — tạo bình chọn **[host]**
Request:
```json
{ "question": "Chọn khung giờ họp?", "type": "single", "options": ["9h", "14h", "16h"] }
```
- `type` ∈ `single | multiple`. `options`: 2..`max-options` phần tử, mỗi phần tử không rỗng.
Response `200`: `PollView` (poll vừa mở, mọi option voteCount=0).
Lỗi: `400 VALIDATION_FAILED` (câu hỏi/option sai giới hạn); `403 FORBIDDEN` (không phải host); `409 CONFLICT` (đã có poll đang mở — R6).
Side-effect: phát `call.poll.opened` tới mọi participant.

### POST `/api/calls/{callId}/polls/{pollId}/vote` — bỏ phiếu **[participant]**
Request:
```json
{ "optionIds": ["<optId>"] }
```
- `single`: đúng 1 phần tử. `multiple`: ≥1 phần tử cùng poll.
Response `200`: `PollView` (kết quả tổng hợp mới nhất).
Lỗi: `400` (số option không khớp type / option không thuộc poll); `403` (không phải participant); `409 CONFLICT` (đã bỏ phiếu rồi — khoá sau submit, R3; hoặc poll đã đóng).
Side-effect: phát `call.poll.results`.

### POST `/api/calls/{callId}/polls/{pollId}/close` — đóng bình chọn **[host]**
Response `200`: `PollView` (`closed=true`). Idempotent: đóng poll đã đóng trả `200` không đổi.
Lỗi: `403` (không phải host); `404` (poll không thuộc call).
Side-effect: phát `call.poll.closed`.

### GET `/api/calls/{callId}/polls` — trạng thái hiện tại **[participant]**
Response `200`: `{ "activePoll": PollView | null, "history": [PollView...] }`. Dùng khi join giữa chừng (FR-015) và khôi phục sau mất kết nối (FR-016). `PollView` gồm `myVote` (option đã chọn, nếu có).

---

## Q&A

### POST `/api/calls/{callId}/questions` — đặt câu hỏi **[participant]**
Request: `{ "text": "Slide 3 lấy số liệu ở đâu?" }`
Response `200`: `QuestionView`.
Lỗi: `400` (rỗng/quá dài); `403`.
Side-effect: phát `call.qa.created`.

### POST `/api/calls/{callId}/questions/{questionId}/upvote` — upvote/rút lại **[participant]**
Request: `{ "up": true }` (true = upvote, false = rút lại).
Response `200`: `QuestionView` (upvoteCount + upvotedByMe cập nhật). Idempotent.
Side-effect: phát `call.qa.updated`.

### POST `/api/calls/{callId}/questions/{questionId}/answer` — đánh dấu đã trả lời **[host]**
Request: `{ "answered": true }`.
Response `200`: `QuestionView`. Idempotent.
Lỗi: `403` (không phải host).
Side-effect: phát `call.qa.updated`.

### GET `/api/calls/{callId}/questions` — danh sách **[participant]**
Response `200`: `{ "questions": [QuestionView...] }` xếp giảm dần theo `upvoteCount` rồi `createdAt` (FR-013b). Dùng khi join giữa chừng.

---

## Schema DTO (tham chiếu)

```
PollView     { id, question, type, closed, options: [OptionResult], myVote: [optionId]|null }
OptionResult { optionId, text, voteCount }
QuestionView { id, text, askerId, answered, upvoteCount, upvotedByMe, createdAt }
```

Ghi chú toàn vẹn: mọi `voteCount`/`upvoteCount` do backend tính từ DB — client chỉ hiển thị, không tự cộng trừ (nguồn sự thật duy nhất).
