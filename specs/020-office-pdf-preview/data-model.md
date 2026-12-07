# Data Model: Xem nhanh tài liệu Office (convert PDF nội bộ)

**Feature**: 020-office-pdf-preview | **Ngày**: 2026-07-17

## Thay đổi lưu trữ: bảng `attachments` (migration V44)

Thêm cột theo dõi bản PDF phái sinh cho một attachment gốc. KHÔNG tạo bảng mới.

| Cột mới | Kiểu | Mặc định | Ý nghĩa |
|---|---|---|---|
| `pdf_object_key` | varchar(255) NULL | NULL | Object key của bản PDF trong bucket (`pdf/{yyyy}/{MM}/{id}.pdf`); NULL khi chưa/không có. |
| `pdf_status` | varchar(20) NOT NULL | `'NONE'` | Vòng đời bản PDF: `NONE` / `READY` / `FAILED`. |
| `pdf_generated_at` | timestamptz NULL | NULL | Thời điểm convert xong (để có thể áp TTL thử-lại cho FAILED nếu cần sau này). |

CHECK ràng buộc `pdf_status IN ('NONE','READY','FAILED')`.

### Máy trạng thái `pdf_status`

```
NONE     → (user chạm lần đầu, đủ điều kiện) → đang convert (khoá in-process)
  ├─ convert OK   → READY   (pdf_object_key set, pdf_generated_at set)
  └─ convert lỗi  → FAILED
READY    → phục vụ link ngay, không convert lại (US2)
FAILED   → không tự convert lại trong phiên; client fallback tải file gốc
* (bất kỳ) khi file gốc bị xoá → object PDF bị xoá, row gốc chuyển DELETED
```

Chỉ attachment có định dạng Office trong allowlist mới đi vào máy trạng thái này; định dạng khác giữ `NONE` vĩnh viễn (không bao giờ convert).

## Thực thể khái niệm

### Tài liệu Office đính kèm (đọc/ghi)
`AttachmentEntity` sẵn có + 3 cột mới. Các trường dùng: `id`, `object_key` (file gốc), `mime`, `name`, `size_bytes`, `status`, và `pdf_object_key`/`pdf_status`/`pdf_generated_at`.

### Bản xem PDF (rendition) — không phải entity riêng
Biểu diễn bằng bộ 3 cột trên. Object nằm ở bucket `chat-attachments`, key `pdf/...`. Vòng đời gắn attachment gốc.

## Client (Flutter) — mở rộng phân loại

`PreviewKind` (feature 019) thêm giá trị **`office`**:

| Giá trị | Điều kiện suy ra | Hành động khi chạm |
|---|---|---|
| `image` / `video` / `pdf` | như 019 | viewer tương ứng (đã có) |
| **`office`** | mime hoặc đuôi ∈ {doc, docx, xls, xlsx, ppt, pptx} | `DocumentViewer` chế độ office (chuẩn bị PDF rồi render) |
| `downloadOnly` | còn lại | tải về / mở app ngoài |

Mime Office nhận diện (chính) + đuôi (phụ, khi mime generic):
- Word: `application/msword`, `application/vnd.openxmlformats-officedocument.wordprocessingml.document`
- Excel: `application/vnd.ms-excel`, `application/vnd.openxmlformats-officedocument.spreadsheetml.sheet`
- PowerPoint: `application/vnd.ms-powerpoint`, `application/vnd.openxmlformats-officedocument.presentationml.presentation`

## Bất biến (invariants)

- **INV-1**: Một attachment Office chỉ có tối đa một bản PDF READY; convert đồng thời bị dedupe (FR-010).
- **INV-2**: `pdf_object_key` chỉ khác NULL khi `pdf_status = READY`.
- **INV-3**: Khi attachment gốc chuyển `DELETED` (file gốc bị purge), object `pdf_object_key` phải bị xoá và không còn cấp link (FR-011/SC-006).
- **INV-4**: Nội dung tài liệu chỉ đi giữa backend ↔ dịch vụ convert nội bộ ↔ bucket nội bộ; không ra ngoài (FR-002/SC-004).
- **INV-5**: Người dùng tải về luôn nhận **file gốc** (`object_key`), không phải `pdf_object_key` (FR-005).
