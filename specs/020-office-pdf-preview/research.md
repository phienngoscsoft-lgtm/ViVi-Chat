# Research: Xem nhanh tài liệu Office (convert PDF nội bộ)

**Feature**: 020-office-pdf-preview | **Ngày**: 2026-07-17

Mỗi mục: Quyết định · Lý do · Phương án đã cân nhắc.

## R1 — Công cụ chuyển đổi Office → PDF

**Quyết định**: Dùng **Gotenberg 8** (bọc LibreOffice headless), gọi qua HTTP `POST /forms/libreoffice/convert`, chạy như một service riêng trong docker-compose.

**Lý do**:
- Ranh giới sạch: backend chỉ gọi HTTP nội bộ, không phải cài LibreOffice trên host backend, không quản lý vòng đời tiến trình soffice.
- Convert được doc/docx/xls/xlsx/ppt/pptx (và nhiều định dạng LibreOffice hỗ trợ) trong một request.
- Container hoá dễ thêm vào compose dev/prod; tự chủ, không phụ thuộc dịch vụ ngoài (thỏa FR-002/SC-004).

**Phương án đã cân nhắc**:
- **JODConverter** (nhúng LibreOffice trong tiến trình JVM): loại vì buộc cài LibreOffice cùng máy backend, coupling nặng, khó cô lập tài nguyên.
- **unoconv/soffice gọi trực tiếp**: loại vì phải tự quản process, tạp nham, khó timeout/khoá.
- Viewer online MS/Google: đã loại từ khâu tư vấn (vi phạm riêng tư).

## R2 — Convert theo yêu cầu (on-demand) vs sẵn (eager)

**Quyết định**: **On-demand** — chỉ convert khi người dùng chạm tài liệu lần đầu; **cache** kết quả cho lần sau.

**Lý do**: Phần lớn attachment không bao giờ được mở xem nhanh; convert sẵn mọi file khi upload lãng phí CPU/lưu trữ. On-demand + cache đạt cân bằng: chờ một lần cho cả nhóm (US2), tài nguyên chỉ tốn cho file thực sự được xem.

**Phương án đã cân nhắc**: convert ngay khi upload (eager) — loại vì lãng phí và làm chậm luồng gửi tin.

## R3 — Đồng bộ (blocking) vs bất đồng bộ (job + polling)

**Quyết định**: Endpoint **đồng bộ có timeout**: client gọi "chuẩn bị PDF", backend trả link khi xong; nếu chưa cache thì convert ngay trong request (giới hạn thời gian), trả về khi hoàn tất hoặc lỗi.

**Lý do**:
- Khớp trải nghiệm "chạm → chờ (spinner) → xem", client chỉ cần một lần gọi, không cần vòng lặp poll.
- Quy mô app cá nhân/nhóm nhỏ: số convert đồng thời thấp; giữ thread trong ~15–20s chấp nhận được.
- Đơn giản hơn hẳn cơ chế job + trạng thái + polling.

**Phương án đã cân nhắc**: job nền + client poll trạng thái — mạnh hơn khi tải cao nhưng phức tạp (endpoint status, polling, backpressure). Ghi nhận là hướng nâng cấp nếu sau này tải lớn.

## R4 — Chống convert trùng lặp (idempotent, FR-010)

**Quyết định**: Trạng thái PDF lưu ở DB là nguồn sự thật (`pdf_status`); dedupe request đồng thời bằng **khoá trong tiến trình theo `attachmentId`** (giả định backend chạy một instance).

**Lý do**: Hai người mở cùng lúc → chỉ một luồng convert, luồng còn lại chờ cùng kết quewt. DB status giúp lần mở sau bỏ qua convert. App hiện triển khai single-instance (khớp các job `@Scheduled` hiện có).

**Phương án đã cân nhắc**: PostgreSQL advisory lock (đa instance) — chưa cần; ghi chú là bước nâng cấp nếu scale ngang.

## R5 — Lưu bản PDF & vòng đời (dọn rác)

**Quyết định**: Thêm cột vào bảng `attachments` (migration mới **V44**): `pdf_object_key`, `pdf_status` (NONE/READY/FAILED), `pdf_generated_at`. Object PDF đặt theo mẫu `pdf/{year}/{MM}/{id}.pdf` trong cùng bucket `chat-attachments`. Dọn bản PDF khi file gốc bị xoá — mở rộng GC hiện có (`MessageGcJob`/`AttachmentGcJob`).

**Lý do**: Tái dùng bảng/bucket sẵn có, không thêm bảng join. `pdf_status` cho phép lần sau biết đã READY (mở nhanh) hay FAILED (khỏi thử lại vô ích trong TTL). Vòng đời PDF gắn gốc → khi purge object gốc thì xoá luôn object PDF (thỏa FR-011/SC-006).

**Phương án đã cân nhắc**: bảng `attachment_renditions` riêng — linh hoạt cho nhiều loại rendition sau này, nhưng thừa cho phạm vi hiện tại (Constitution IV — không over-engineer). Giữ cột trên `attachments`.

## R6 — Cấp link cho client xem bản PDF

**Quyết định**: Thêm endpoint mới trả link tới **object PDF** sau khi đảm bảo đã convert; render dùng lại `pdfrx` như PDF thường. Nút "Tải về máy" tải **file gốc** qua link gốc (refreshUrl hiện có) — tách nguồn render và nguồn tải.

**Lý do**: `pdfrx` fetch bytes nên `Content-Disposition` của presigned không ảnh hưởng việc render (không cần biến thể inline — đơn giản hoá; ghi chú lại để không nhầm). Tách render-source vs download-source đúng yêu cầu FR-005 (tải bản gốc, không tải PDF).

**Phương án đã cân nhắc**: dùng chung một link (tải luôn PDF) — loại vì vi phạm FR-005 (người dùng muốn file gốc).

## R7 — Giới hạn tài nguyên & timeout (FR-007/FR-009)

**Quyết định**: Cấu hình (`@ConfigurationProperties`, khối `app.office-convert`):
- `gotenberg-url`
- `timeout-seconds` (mặc định ~20s) cho mỗi convert
- `max-source-mb` (mặc định ~25MB) — vượt thì không convert, trả lỗi "quá lớn" → client mời tải về
- allowlist định dạng nguồn (doc/docx/xls/xlsx/ppt/pptx)

**Lý do**: Bảo vệ máy chủ khỏi file khổng lồ/hỏng làm treo LibreOffice; mọi thất bại quy về "mời tải file gốc" (không magic number — đẩy lên config, Constitution III).

## R8 — Dispatch phía client (nối tiếp 019)

**Quyết định**: Mở rộng `PreviewKind` thêm `office`. `previewKindOf`: nhận diện mime/đuôi Office → `office`. `MessageBubbleFile._open`: `office` → mở `DocumentViewer` ở "chế độ office" (gọi backend chuẩn bị PDF, render link PDF trả về, nút tải về dùng link gốc). `DocumentViewer` tổng quát hoá: nhận nguồn-render (Future<String> hoặc url) tách khỏi nguồn-tải (attachment gốc).

**Lý do**: Tái dùng tối đa 019; thay đổi client nhỏ, khu trú. Giữ hướng phụ thuộc `features → data`.

## Tóm tắt phụ thuộc mới

| Thành phần | Thêm mới | Ghi chú |
|---|---|---|
| Service `gotenberg` (compose dev + prod) | ✅ | Convert Office→PDF nội bộ |
| Cột `pdf_*` trên `attachments` (V44) | ✅ | Trạng thái + key bản PDF |
| Endpoint chuẩn bị/cấp link PDF | ✅ | Đồng bộ, có timeout + dedupe |
| Khối config `app.office-convert` | ✅ | url, timeout, max-mb, allowlist |
| Client: `PreviewKind.office` + DocumentViewer office-mode | ✅ | Nối tiếp 019 |
| Backend gọi HTTP (mẫu `CentrifugoClient` WebClient) | ♻️ | Multipart tới Gotenberg |
