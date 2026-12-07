# Data Model: Xem nhanh tài liệu đính kèm

**Feature**: 019-document-quick-preview | **Ngày**: 2026-07-17

Feature này **không thêm/đổi dữ liệu lưu trữ** (không migration, không entity backend mới). Chỉ đọc thuộc tính `Attachment` sẵn có để quyết định cách mở. Phần dưới mô tả model client liên quan.

## Thực thể sẵn có được đọc: `Attachment` (client)

Nguồn: `chat_frontend/lib/data/models/attachment.dart`. Các trường feature này dùng:

| Trường | Kiểu | Vai trò trong feature |
|---|---|---|
| `id` | `String?` | Để gọi `refreshUrl(id)` xin link presigned mới trước khi mở. |
| `url` | `String` | Link presigned GET để nạp nội dung xem nhanh / tải về. |
| `mime` | `String` | Nguồn phân loại chính (image/video/pdf/khác). |
| `name` | `String?` | Nguồn phân loại phụ (đuôi `.pdf`); tên hiển thị + tên khi tải về. |
| `size` | `int` | Hiển thị dung lượng (đã có ở thẻ file). |

Feature **không** thay đổi cấu trúc `Attachment`.

## Khái niệm mới (client, không lưu trữ)

### `PreviewKind` — khả năng xem nhanh của một attachment

Enum suy ra từ `mime` + `name`, quyết định UI mở gì khi người dùng chạm:

| Giá trị | Điều kiện suy ra | Hành động khi chạm |
|---|---|---|
| `image` | `mime` bắt đầu `image/` | Mở `MediaViewer` (đã có) |
| `video` | `mime` bắt đầu `video/` | Mở `VideoViewer` (đã có) |
| `pdf` | `mime == application/pdf` **hoặc** `name` kết thúc `.pdf` | Mở `DocumentViewer` (mới) |
| `downloadOnly` | còn lại | Giữ hành vi tải về / mở app ngoài (đã có) |

Quy tắc suy ra là một hàm thuần cạnh domain attachment (không đặt ở `utils` chung). Đây là điểm mở rộng: giai đoạn sau thêm `office`/`text` chỉ cần thêm nhánh, không sửa nơi gọi (Open/Closed — Constitution III).

### Trạng thái màn `DocumentViewer` (PDF)

State cục bộ của màn xem nhanh PDF, không persist:

```
loading   → đang refresh link + nạp trang đầu
ready     → render PDF (cuộn nhiều trang, zoom)
forbidden → 403 / mất quyền  → thông báo "không có quyền xem"
error     → mạng/hỏng file    → thông báo + nút "Thử lại" và/hoặc "Tải về máy"
```

Chuyển trạng thái:
- `loading → ready`: nạp trang đầu thành công.
- `loading → forbidden`: refresh/nạp trả 403.
- `loading → error`: lỗi mạng hoặc không render được.
- `error → loading`: người dùng bấm "Thử lại".
- mọi trạng thái → thoát: đóng viewer, không để lại file trên máy (FR-009).

## Bất biến (invariants)

- **INV-1**: Mở xem nhanh KHÔNG tạo bản lưu cố định trong bộ nhớ người dùng; chỉ hành động "Tải về máy" mới lưu (SC-002, FR-009).
- **INV-2**: `downloadOnly` không bao giờ mở viewer preview — tránh gợi ý sai (FR-005, FR-002 của US3).
- **INV-3**: Trước khi mở bất kỳ preview nào, link presigned phải được làm mới nếu attachment có `id` (FR-006).
