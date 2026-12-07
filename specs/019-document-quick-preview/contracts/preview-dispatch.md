# Contract: Dispatch xem nhanh khi chạm attachment

**Feature**: 019-document-quick-preview

Đây là "hợp đồng" hành vi UI (không phải REST API — feature thuần client). Mô tả **đầu vào → hành động** khi người dùng chạm một attachment trong khung chat, để test đối chiếu.

## Hàm phân loại: `previewKindOf(Attachment) → PreviewKind`

| # | mime | name (đuôi) | Kết quả | 
|---|---|---|---|
| C1 | `image/png`, `image/jpeg`, `image/*` | bất kỳ | `image` |
| C2 | `video/mp4`, `video/*` | bất kỳ | `video` |
| C3 | `application/pdf` | bất kỳ | `pdf` |
| C4 | `application/octet-stream` (generic) | `*.pdf` | `pdf` |
| C5 | `application/vnd...` (docx/xlsx/pptx) | `.docx/.xlsx/.pptx` | `downloadOnly` |
| C6 | `application/zip` | `.zip` | `downloadOnly` |
| C7 | `text/plain` | `.txt` | `downloadOnly` |
| C8 | rỗng/không rõ | không đuôi | `downloadOnly` |

Ưu tiên: mime khớp trước (C1–C3, C5–C7); chỉ khi mime generic mới xét đuôi (C4).

## Hành vi khi chạm (dispatch)

| PreviewKind | Hành động | Yêu cầu liên quan |
|---|---|---|
| `image` | Refresh link → mở `MediaViewer` in-app, có nút "Tải về máy" | FR-004 |
| `video` | Refresh link → mở `VideoViewer` in-app, có nút "Tải về máy" | FR-004 |
| `pdf` | Refresh link → mở `DocumentViewer` in-app (cuộn/zoom), có nút "Tải về máy" | FR-001, FR-002, FR-003, FR-006 |
| `downloadOnly` | Refresh link → `downloadFile` (share/lưu/blob như hiện tại) | FR-005 |

## Hành vi trong `DocumentViewer` (PDF)

| Tình huống | Kỳ vọng | Yêu cầu |
|---|---|---|
| Nạp thành công | Hiển thị nội dung PDF, cuộn nhiều trang, pinch/zoom | FR-003 |
| Đang nạp | Hiển thị spinner | FR-011 |
| Bấm "Tải về máy" | Gọi `downloadFile`, phản hồi xác nhận | FR-002 |
| Refresh trả 403 / mất quyền | Thông báo "không có quyền xem tài liệu này", không render | FR-007 |
| Lỗi mạng | Thông báo + nút "Thử lại" | FR-011 |
| Render thất bại (file hỏng / nền tảng không hỗ trợ) | Thông báo "không xem nhanh được" + nút "Tải về máy" | FR-008 |
| Đóng viewer | Về đúng vị trí chat, không để lại file đã lưu trên máy | FR-009 |

## Bất biến kiểm được

- Chạm một PDF **không** làm xuất hiện file trong bộ nhớ máy (chỉ "Tải về máy" mới lưu) — SC-002.
- Chạm một `.docx` **không** mở viewer preview — INV-2 / FR-005.
- Trên nền tảng không render được PDF, dispatch `pdf` phải suy biến an toàn về tải-về thay vì màn trắng — FR-010.
