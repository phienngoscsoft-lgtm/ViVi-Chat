# Contract: Dấu vết vòng đời, thêm phương án, cài đặt bình chọn

**Feature**: 026-room-poll (đợt 2) | **Trạng thái**: ba endpoint mới + một trường mới trong `PollRef`

Ba nhóm chức năng phục vụ chip thông báo, mục "Thêm phương án" và bảng cài đặt trong ảnh tham chiếu Zalo.

---

## 1. `GET /api/polls/events` — dấu vết vòng đời

Query: `conversationId` (bắt buộc) · `from` (epoch ms, tuỳ chọn) · `before` (epoch ms, tuỳ chọn).

Trả dấu vết trong cửa sổ thời gian, khuôn giống `GET /api/rooms/{roomId}/pins`:

```json
{
  "events": [
    { "id": "pe_...", "pollId": "p_...", "actorId": "u_alice",
      "action": "created", "question": "Tối nay ăn gì ?",
      "messageId": "m_...", "createdAt": 1753800000000 }
  ]
}
```

`action` ∈ `created` · `voted` · `shared`.

**Không có `pinned`/`unpinned`** — chip ghim lấy từ `message_pin_events` sẵn có; client chỉ đổi câu chữ khi tin được ghim có `contentType = 'poll'`. Đây là quyết định có chủ ý: nhân đôi dấu vết ghim sẽ tạo hai nguồn sự thật cho cùng một hành động.

**Lọc "chỉ mình thấy" làm ở client.** Máy chủ trả mọi dấu vết `voted`; client chỉ dựng chip khi `actorId` là chính mình (FR-061). Lý do không lọc ở máy chủ: danh tính người bỏ phiếu vốn đã công khai qua `voterIds`, nên lọc chỉ thêm nhánh mà không thêm bảo mật.

Quyền: thành viên hội thoại. Không phải thành viên → 403 `NOT_A_MEMBER`.

Realtime: `poll.event` trên kênh hội thoại, payload là một phần tử `events[]`.

---

## 2. `POST /api/polls/{id}/options` — thêm phương án

```json
{ "text": "Bún chả" }
```

→ `PollRef` (snapshot đầy đủ sau khi thêm).

| Điều kiện | Kết quả |
|---|---|
| Không phải thành viên hội thoại | 403 `NOT_A_MEMBER` |
| `allowAddOptions = false` | 403 `ACTION_FORBIDDEN` |
| Bình chọn đã đóng | 400 `POLL_CLOSED` |
| Nội dung trùng phương án đã có (chuẩn hoá: bỏ khoảng trắng thừa, không phân biệt hoa thường) | 409 `OPTION_EXISTS` |
| Đã đủ 10 phương án | 400 `TOO_MANY_OPTIONS` |
| `text` rỗng hoặc > 200 ký tự | 400 `VALIDATION_FAILED` |

`position` = lớn nhất hiện có + 1 → phương án mới luôn xếp cuối (FR-052).

**Chống đua ghi ở lớp dữ liệu**: unique index `(poll_id, lower(btrim(text)))`. Hai người thêm cùng nội dung cùng lúc thì một người nhận 409 từ ràng buộc, không dựa vào kiểm tra trong ứng dụng.

Realtime: phát `poll.updated` (snapshot mới) như mọi thay đổi bình chọn khác.

---

## 3. `PATCH /api/polls/{id}/settings` — cài đặt

```json
{ "allowAddOptions": true, "closed": false }
```

Cả hai trường đều tuỳ chọn; chỉ trường có mặt mới được áp dụng. → `PollRef`.

| Điều kiện | Kết quả |
|---|---|
| Không phải người tạo | 403 `ACTION_FORBIDDEN` |
| Bình chọn không tồn tại | 404 `NOT_FOUND` |

Đóng bình chọn qua đây **thay cho** `POST /api/polls/{id}/close`. Endpoint cũ giữ nguyên để không phá client đang chạy, hai đường cùng dẫn tới một hành vi.

---

## 4. Thay đổi trong `PollRef`

Thêm **một** trường, không đổi trường nào đang có:

```
PollRef
├── … (giữ nguyên)
└── allowAddOptions: boolean     ← MỚI
```

Client dùng nó để quyết định có hiện mục "Thêm phương án" hay không (FR-050). Client cũ bỏ qua trường lạ nên không bị ảnh hưởng.

---

## 5. Kiểm chứng

`PollControllerIT`:

- `@Nested "Thêm phương án"` — thành công · trùng nội dung 409 · quá 10 phương án 400 · chưa bật cho phép 403 · bình chọn đã đóng 400.
- `@Nested "Cài đặt bình chọn"` — người tạo đổi được · người khác 403 · đóng qua settings có hiệu lực như `close`.
- `@Nested "Dấu vết bình chọn"` — tạo/bỏ phiếu/chuyển tiếp sinh đúng `action`; endpoint đọc lọc đúng theo `from`/`before`.
