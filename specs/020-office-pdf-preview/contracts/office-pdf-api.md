# Contract: API chuẩn bị & cấp link bản xem PDF cho tài liệu Office

**Feature**: 020-office-pdf-preview

Endpoint mới bổ sung vào package attachment. Auth: JWT qua `AuthFilter` (userId từ token), như các endpoint attachment hiện có.

## GET /api/attachments/{id}/pdf

Đảm bảo tài liệu Office `{id}` đã có bản PDF (convert nếu chưa), rồi trả link để client xem nhanh. **Đồng bộ, có timeout** (convert trong request nếu cần).

### Request
- Path: `id` — attachmentId.
- Header: `Authorization: Bearer <jwt>`.
- Rate limit: theo mẫu attachment (vd 60/60s).

### Response 200 — sẵn sàng
```json
{
  "status": "ready",
  "url": "https://.../pdf/2026/07/att_xxx.pdf?sig=...",
  "expiresAt": 1752710400000
}
```
`url` trỏ tới **bản PDF** (để render bằng pdfrx), presigned ngắn hạn như GET file thường.

### Response 4xx/5xx — không xem nhanh được (client fallback tải file gốc)
| Mã | Khi nào | Envelope `error` |
|---|---|---|
| 403 | userId không thuộc hội thoại chứa tài liệu | `FORBIDDEN` |
| 404 | attachment không tồn tại / đã xoá | `NOT_FOUND` |
| 415 | định dạng không thuộc allowlist Office | `UNSUPPORTED_MEDIA_TYPE` |
| 413 | file gốc vượt `max-source-mb` | `PAYLOAD_TOO_LARGE` |
| 422 | convert thất bại (file hỏng/quá phức tạp) | `CONVERSION_FAILED` |
| 504 | convert vượt `timeout-seconds` | `CONVERSION_TIMEOUT` |

Mọi mã lỗi trên → client hiển thị "không xem nhanh được" + nút "Tải về máy" (file gốc). Envelope theo `common/ApiError` hiện có.

### Hành vi máy chủ (tuần tự)
1. Nạp attachment; 404 nếu không có / DELETED.
2. `canUserAccess(id, userId)`; 403 nếu không thuộc hội thoại (tái dùng cơ chế 016).
3. Không thuộc allowlist Office → 415.
4. `pdf_status = READY` → presign `pdf_object_key`, trả 200 ngay (US2, không convert lại).
5. `pdf_status = FAILED` → 422 ngay (không thử lại trong phiên).
6. `pdf_status = NONE`:
   - Kiểm `size_bytes > max-source-mb` → 413.
   - Lấy khoá in-process theo `id` (dedupe FR-010). Nếu luồng khác đang convert → chờ cùng kết quả.
   - Tải bytes gốc từ bucket → POST multipart tới Gotenberg `/forms/libreoffice/convert` (timeout).
   - OK → `upload(pdfKey, pdfBytes)`, set `pdf_object_key`, `pdf_status=READY`, `pdf_generated_at` → presign → 200.
   - Timeout → 504 (không đổi status, cho phép thử lại lần sau) **hoặc** đánh FAILED tùy chính sách; mặc định để `NONE` khi timeout để lần sau thử lại, đánh `FAILED` khi convert trả lỗi nội dung.

## Client dispatch (nối tiếp contract 019)

| PreviewKind | Hành động khi chạm |
|---|---|
| `office` | Mở `DocumentViewer` office-mode → gọi `GET /{id}/pdf` → render `url` (PDF). Nút "Tải về máy" → tải **file gốc** qua `GET /{id}/url` (refreshUrl). Lỗi bất kỳ → thông báo + nút tải file gốc. |
| khác | như feature 019 |

## Bất biến kiểm được
- Gọi `/{id}/pdf` cho **file .docx của hội thoại mình** → 200 + link PDF; render được.
- Gọi cho tài liệu **không phải thành viên** → 403, không lộ link.
- Gọi cho **.zip** → 415 (không convert).
- Gọi lần 2 (đã READY) → 200 **không convert lại** (đo bằng không phát sinh call Gotenberg).
- Nút tải về trả **file gốc** đúng định dạng, không phải PDF.
