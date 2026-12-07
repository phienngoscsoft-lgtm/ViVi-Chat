# Quickstart: Xem nhanh tài liệu Office (convert PDF nội bộ)

**Feature**: 020-office-pdf-preview

## Chuẩn bị hạ tầng

1. Thêm service Gotenberg vào `docker-compose.dev.yml` rồi bật:
   ```bash
   make up   # hoặc: docker compose -f docker-compose.dev.yml up -d gotenberg
   ```
   Kiểm tra Gotenberg sống: `curl http://localhost:<port>/health` → `{"status":"up"}`.
2. Backend cấu hình khối `app.office-convert` (url Gotenberg, timeout, max-source-mb, allowlist). Dev trỏ `http://localhost:<port>`; prod trỏ `http://gotenberg:3000`.
3. Chạy migration V44 (tự động khi `make backend`).
4. Frontend: `cd chat_frontend && flutter pub get` (không thêm package mới — tái dùng pdfrx của 019).

## Kịch bản kiểm thử tay

### US1 — Xem nhanh Office lần đầu (P1)
1. Gửi một file `.docx` (và thử `.xlsx`, `.pptx`) vào hội thoại.
2. Phía người nhận chạm vào tài liệu.
   - ✅ Hiện trạng thái "đang chuẩn bị", rồi mở bản xem nhanh trong app (cuộn/zoom).
   - ✅ Không có file lưu vào bộ nhớ máy.
3. Bấm "Tải về máy".
   - ✅ Tải về đúng **file gốc** `.docx` (không phải PDF).

### US2 — Mở lại tức thì (P2)
1. Đóng rồi mở lại tài liệu vừa xem.
   - ✅ Mở gần như tức thì, không lặp "đang chuẩn bị".
2. Bằng tài khoản khác trong cùng hội thoại, mở tài liệu đó.
   - ✅ Cũng mở nhanh (dùng bản đã chuẩn bị), không convert lại (kiểm log Gotenberg không có request mới).

### US3 — Không chuẩn bị được (P3)
1. Gửi một file `.docx` cố tình hỏng (đổi tên file .zip thành .docx), chạm vào.
   - ✅ Sau thời gian chờ, báo "không xem nhanh được" + nút tải file gốc, không treo.
2. Gửi một `.zip`, chạm vào.
   - ✅ Đi luồng tải về như trước, KHÔNG cố convert.

### Edge cases
- **Mất quyền**: rời nhóm rồi chạm tài liệu Office cũ → 403 → "không có quyền xem".
- **Đồng thời**: hai máy chạm cùng lúc một tài liệu chưa chuẩn bị → chỉ một lần convert (log Gotenberg 1 request), cả hai cùng mở được.
- **File gốc bị xoá**: xoá tin chứa tài liệu → sau GC, gọi lại `/{id}/pdf` không còn xem được nội dung.
- **Đa nền tảng**: lặp US1 trên mobile/desktop/web.

## Kiểm thử tự động

Backend (`chat-backend`):
```bash
./mvnw test
```
- IT cho `GET /api/attachments/{id}/pdf`: 200 ready (mock convert), 403 non-member, 415 non-office, 422 convert lỗi, và lần 2 không gọi convert (dedupe/cache).
- Convert client (Gotenberg) mock ở tầng interface để không cần service thật trong test.

Frontend (`chat_frontend`):
```bash
flutter test && dart format .
```
- Unit `previewKindOf` thêm case Office → `PreviewKind.office`.
- Widget: chạm bubble `.docx` → mở `DocumentViewer` office-mode (gọi repo chuẩn bị PDF, mock trả link).
