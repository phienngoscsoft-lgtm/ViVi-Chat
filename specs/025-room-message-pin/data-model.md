# Data Model: Ghim tin nhắn trong nhóm

**Feature**: 025-room-message-pin | **Ngày**: 2026-07-29 | **Phase**: 1

## Tóm tắt

**Không có migration nào trong feature này.** Mọi bảng cần dùng đã tồn tại và đã khoá theo `conversation_id` — vốn dùng chung cho cả hội thoại 1-1 lẫn nhóm. Feature chỉ mở đường ghi/đọc cho hội thoại kiểu `room`.

## Bảng đã có — dùng nguyên trạng

### `message_pins` (V3)

Một dòng = một tin đang được ghim. PK là `message_id` → mỗi tin tối đa một trạng thái ghim (FR-006).

| Cột | Vai trò trong feature này |
|---|---|
| `message_id` (PK) | Tin được ghim |
| `conversation_id` | **Điểm mấu chốt** — đã trung lập với loại hội thoại, không cần đụng tới |
| `pinned_by` | Người ghim; hiển thị trong banner và chip dấu vết |
| `pinned_at` | Sắp xếp danh sách ghim mới → cũ (FR-008) và cắt trần 50 mục (FR-008a) |

Truy vấn dùng lại nguyên vẹn: `findByConversationIdOrderByPinnedAtDesc(conversationId)`.

**⚠️ Không còn ràng buộc khoá ngoại tới `messages`**: V3 tạo `message_id` với `REFERENCES messages(id) ON DELETE CASCADE`, nhưng **V27 (partition `messages`) đã DROP ràng buộc này** — Postgres không cho khoá ngoại trỏ tới bảng partition. Hệ quả trực tiếp cho feature này: xoá một tin đang được ghim sẽ **để lại dòng ghim mồ côi** trong `message_pins`. Vì vậy bước lọc "bỏ qua mục ghim trỏ tới tin không còn tồn tại" (FR-010) là **lớp lọc bắt buộc ở tầng đọc**, không phải phòng thủ thừa. Test `listRoomPins_skipsPinsPointingToDeletedMessage` khoá đúng hành vi này.

**Ràng buộc mới ở tầng đọc, không phải tầng dữ liệu**: chỉ lấy 50 dòng đầu (FR-008a). Ghim vượt 50 vẫn tồn tại trong bảng và quay lại danh sách khi các ghim mới hơn bị gỡ.

### `message_pin_events`

Một dòng = một lần ghim/bỏ ghim, để người mở nhóm sau vẫn thấy dấu vết (FR-013).

| Cột | Vai trò trong feature này |
|---|---|
| `id` | Khử trùng lặp phía client (FR-015, SC-008) |
| `conversation_id` | Lọc dấu vết theo nhóm |
| `message_id`, `actor_id`, `action` | Dựng câu "X đã ghim/bỏ ghim một tin nhắn" |
| `message_preview` | Ảnh chụp nội dung tại thời điểm thao tác (tối đa 60 ký tự) |
| `created_at` | Chèn đúng vị trí trên dòng thời gian; lọc theo cửa sổ `from`/`before` |

Truy vấn dùng lại nguyên vẹn: `findFrom(conversationId, fromInclusive)` và `findInRange(conversationId, fromInclusive, beforeExclusive)`.

### `conversations`

Chỉ đọc cột `type` để chọn kênh realtime. Đây là chỗ đang chặn nhóm — sau feature này, `type = "room"` được chấp nhận và ánh xạ sang kênh `chat:room:{id}`.

### `conversation_members`

Chỉ đọc, để xác định quyền: có dòng `(conversation_id, user_id)` ⇒ được ghim và được xem danh sách ghim. **Không đọc cột `role`** — mọi vai trò đều ghim được (FR-002). **Không đọc `history_cleared_at`** khi dựng danh sách ghim (FR-010a).

## Quan hệ

```
conversations (type: dm | room)
    │
    ├──< conversation_members ──> quyền ghim (mọi vai trò)
    │
    ├──< messages ──< message_pins        (tối đa 1 pin / tin)
    │                      │
    └──< message_pin_events ┘             (nhiều dấu vết / tin)
```

## Vòng đời trạng thái ghim

```
[chưa ghim] ──ghim──> [đang ghim] ──bỏ ghim──> [chưa ghim]
     │                     │
     │                     └── ghim lại: không đổi gì, không sinh dấu vết (FR-005)
     └── bỏ ghim khi chưa ghim: không lỗi, không sinh dấu vết (FR-005)

[tin bị xoá cứng] ──> dòng pin còn lại bị bỏ qua khi dựng danh sách (FR-010)
```

Mỗi lần chuyển trạng thái **thật sự xảy ra** sinh đúng một dòng `message_pin_events` và đúng một sự kiện realtime.

## Ghi chú về tính nhất quán

- **Ghi và phát sự kiện cùng transaction**: dòng pin, dòng dấu vết và bản ghi outbox nằm trong cùng một transaction; sự kiện realtime chỉ bay sau khi commit. Hai người thao tác đồng thời trên cùng một tin vẫn cho kết quả cuối cùng nhất quán ở mọi máy vì trạng thái cuối do DB quyết định, không do thứ tự sự kiện tới client.
- **Không có ghim theo từng người**: không thêm bảng phụ nào; mọi thành viên đọc cùng một tập dòng `message_pins` (FR-003, FR-010a).
