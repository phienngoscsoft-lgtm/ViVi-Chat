# Phase 1 — Mô hình dữ liệu

**Feature**: 029-room-permissions | **Date**: 2026-08-02 | **Migration**: V49

## Bảng mới: `room_settings`

Một hàng cho mỗi nhóm. DM không có hàng và không bao giờ cần (FR-004).

| Cột | Kiểu | Null | Mặc định | Ánh xạ tới |
|---|---|---|---|---|
| `conversation_id` | `varchar(40)` | NO | — | PK, FK → `conversations(id)` ON DELETE CASCADE |
| `allow_member_edit_profile` | `boolean` | NO | **`false`** | "Thay đổi tên & ảnh đại diện của nhóm" (FR-009) |
| `allow_member_pin` | `boolean` | NO | `true` | "Ghim tin nhắn, ghi chú, bình chọn" (FR-010) |
| `allow_member_create_note` | `boolean` | NO | `true` | "Tạo mới ghi chú, nhắc hẹn" (FR-011) |
| `allow_member_create_poll` | `boolean` | NO | `true` | "Tạo mới bình chọn" (FR-012) |
| `allow_member_send_message` | `boolean` | NO | `true` | "Gửi tin nhắn" (FR-013) |
| `highlight_admin_messages` | `boolean` | NO | `true` | "Đánh dấu tin nhắn từ trưởng/phó nhóm" (FR-016) |
| `allow_new_member_read_history` | `boolean` | NO | `true` | "Cho phép thành viên mới đọc tin nhắn gần nhất" (FR-018) |
| `updated_at` | `timestamptz` | NO | `now()` | Ai đổi thì không lưu — xem ghi chú dưới |
| `updated_by` | `varchar(40)` | YES | `null` | FK → `users(id)`; giữ để tra khi có tranh chấp |

### Vì sao `allow_member_edit_profile` mặc định `false` còn lại `true`

Mặc định phải tái tạo đúng hành vi đang chạy hôm nay (FR-002). Đổi tên và ảnh nhóm hiện là việc chỉ quản trị viên làm được, nên cờ tương ứng phải TẮT. Sáu cờ còn lại phản ánh trạng thái nới lỏng đang có. Đây là quyết định đã ghi ở QĐ-2 của spec, kèm hệ quả: màn hình sẽ có một ô không tick giữa bốn ô tick.

### Về `updated_by`

Không dùng cho tính năng nào trong đợt này. Giữ lại vì QĐ-1 của spec chấp nhận rủi ro "phó nhóm siết quyền mà trưởng nhóm không hay" — khi có tranh chấp, cột này là thứ duy nhất trả lời được. Một cột `varchar` rẻ hơn nhiều so với việc phải viết migration bổ sung giữa lúc đang cần dữ liệu.

**Không** dựng nhật ký thay đổi đầy đủ ở đợt này — đó là tính năng riêng, không phải thứ nhét kèm.

### Ràng buộc & chỉ mục

- PK trên `conversation_id` là đủ. Mọi truy vấn đều theo khoá chính.
- FK CASCADE: xoá nhóm thì cấu hình đi theo, không để lại rác. Khác với `message_pins` ở V27 (cố ý bỏ FK để chấp nhận pin mồ côi) — ở đây không có lý do nào để giữ cấu hình của một nhóm đã biến mất.
- Không cần `CHECK` nào: kiểu `boolean NOT NULL` đã đóng hết khoảng giá trị.

### Backfill

```sql
INSERT INTO room_settings (conversation_id)
SELECT id FROM conversations WHERE type = 'room'
ON CONFLICT (conversation_id) DO NOTHING;
```

Mọi cột lấy giá trị `DEFAULT`, tức tái tạo đúng hành vi hiện tại. `ON CONFLICT DO NOTHING` để migration chạy lại được mà không hỏng.

Backfill này **không** bắt buộc phải đủ: đường đọc trả bộ mặc định khi thiếu hàng (QĐ-B trong research.md). Backfill chỉ để trạng thái CSDL nhất quán và tra cứu bằng SQL cho ra kết quả đúng.

## Sửa dữ liệu sẵn có

Không đổi schema nào khác. Hai cột sau được **đọc theo cách mới** nhưng giữ nguyên định nghĩa:

| Cột | Dùng mới thế nào |
|---|---|
| `conversation_members.joined_at` | Thành sàn dưới của lịch sử khi `allow_new_member_read_history = false`. Người rời rồi vào lại đã được ghi `joined_at` mới, nên US4 kịch bản 4 thoả sẵn. |
| `conversation_members.role` | Đã dùng cho kiểm quyền; nay còn đi vào payload tin nhắn dưới dạng `senderRole` (QĐ-D). |

## Thực thể phía ứng dụng

### `RoomPermission` (enum, backend)

Năm hằng, mỗi hằng gắn với một cờ và một thông điệp từ chối tiếng Việt (FR-023):

| Hằng | Cờ | Thông điệp khi bị từ chối |
|---|---|---|
| `EDIT_ROOM_PROFILE` | `allow_member_edit_profile` | "Chỉ quản trị viên được đổi tên và ảnh nhóm" |
| `PIN_CONTENT` | `allow_member_pin` | "Chỉ quản trị viên được ghim nội dung trong nhóm này" |
| `CREATE_NOTE` | `allow_member_create_note` | "Chỉ quản trị viên được tạo ghi chú, nhắc hẹn trong nhóm này" |
| `CREATE_POLL` | `allow_member_create_poll` | "Chỉ quản trị viên được tạo bình chọn trong nhóm này" |
| `SEND_MESSAGE` | `allow_member_send_message` | "Nhóm đang khoá, chỉ quản trị viên được gửi tin nhắn" |

Hai cờ `highlight_admin_messages` và `allow_new_member_read_history` **không** nằm trong enum: chúng không chặn hành động nào, chỉ đổi cách dữ liệu được đọc và hiển thị.

### `RoomSettings` (model, frontend)

Bảy trường boolean cùng tên với backend (dạng camelCase), bất biến, có `copyWith` để cập nhật lạc quan. Kèm một hằng `RoomSettings.defaults` khớp đúng bảng mặc định ở trên — dùng khi provider chưa nạp xong, để giao diện không nhấp nháy giữa hai trạng thái.

## Vòng đời

```
Tạo nhóm ──► chèn hàng với toàn bộ mặc định
                    │
                    ├──► Quản trị viên gạt cờ ──► cập nhật hàng + đẩy sự kiện
                    │                              + sinh tin hệ thống (chỉ 2 cờ, FR-024a)
                    │
                    └──► Xoá nhóm ──► CASCADE, hàng biến mất
```

Không có trạng thái trung gian, không có luồng duyệt. Mỗi lần ghi là một `UPDATE` trọn bộ bảy cờ, nên hai quản trị viên sửa cùng lúc thì người ghi sau thắng — xác định được và giống nhau trên mọi thiết bị, đúng yêu cầu ở mục Edge Cases của spec.
