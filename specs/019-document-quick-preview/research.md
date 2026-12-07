# Research: Xem nhanh tài liệu đính kèm trong app

**Feature**: 019-document-quick-preview | **Ngày**: 2026-07-17

Tài liệu này chốt các quyết định kỹ thuật trước khi thiết kế. Mỗi mục theo dạng: Quyết định · Lý do · Phương án đã cân nhắc.

## R1 — Chọn thư viện render PDF đa nền tảng

**Quyết định**: Dùng **`pdfrx`** để render PDF in-app.

**Lý do**:
- Hỗ trợ đủ **6 nền tảng mục tiêu**: iOS, Android, Web, macOS, Windows, Linux — đúng yêu cầu FR-010 (tất cả nền tảng). Web render qua PDFium biên dịch WASM.
- Không phí bản quyền (khác Syncfusion). Đang được bảo trì tích cực.
- API khai báo gọn: `PdfViewer.uri(Uri)` cuộn nhiều trang + pinch-zoom sẵn có → thỏa FR-003 mà không phải tự dựng scroll/zoom.

**Phương án đã cân nhắc**:
- `flutter_pdfview`: chỉ Android/iOS → loại vì không có web/desktop.
- `syncfusion_flutter_pdfviewer`: đa nền tảng nhưng ràng buộc license Syncfusion → loại để tránh vướng bản quyền cho app cá nhân.
- `pdfx`: đa nền tảng nhưng web/desktop kém ổn định hơn `pdfrx` ở thời điểm hiện tại → dự phòng.

## R2 — Nguồn dữ liệu cho PDF: URL trực tiếp vs tải bytes rồi feed

**Quyết định**: Feed **URL presigned** cho viewer (`PdfViewer.uri`), sau khi đã làm mới link (giống luồng `MessageBubbleFile._open` hiện tại). Không tự tải toàn bộ bytes trước.

**Lý do**:
- Tái dùng đúng cơ chế refresh link presigned đang chạy (`AttachmentRepository.refreshUrl`) → nhất quán với ảnh/file hiện có, thỏa FR-006.
- `pdfrx` hỗ trợ tải theo range/stream từ URL → mở nhanh trang đầu, không phải chờ tải hết file (giúp đạt SC-003 < 3 giây).
- Không ghi bytes xuống bộ nhớ người dùng → đúng tinh thần "xem nhanh, không lưu" (SC-002, FR-009).

**Phương án đã cân nhắc**: tải toàn bộ bytes qua `http` rồi `PdfViewer.data(bytes)` — đơn giản hơn về CORS trên một số cấu hình, nhưng chậm với file lớn và vẫn phải giữ bytes trong RAM. Giữ làm fallback nếu R3 phát sinh vấn đề.

## R3 — CORS / truy cập presigned trên Web

**Quyết định**: Ghi nhận **rủi ro CORS trên nền tảng Web** khi viewer fetch trực tiếp từ MinIO; xử lý bằng cấu hình CORS ở bucket MinIO (hạ tầng, không phải code backend). Nếu môi trường không thể bật CORS, Web **suy biến an toàn** về hành vi tải-về (FR-010).

**Lý do**:
- Ảnh hiện hiển thị được trên web vì dùng thẻ `<img>` (không bị CORS chặn *hiển thị*). PDF viewer phải **fetch bytes** → chịu ràng buộc CORS như mọi XHR/fetch cross-origin.
- Đây là cấu hình bucket (allowed origins/methods/headers), nằm ngoài phạm vi "không đổi backend" (giả định của spec chỉ nói không đổi *code* backend/API). Ghi rõ trong quickstart để người vận hành bật.

**Phương án đã cân nhắc**: proxy PDF qua backend (thêm endpoint stream) — vi phạm giả định "backend không đổi" và làm nặng backend → loại ở giai đoạn 1.

## R4 — Ảnh và video: tái dùng viewer in-app đã có

**Quyết định**: **Không xây mới** cho ảnh/video. Ảnh đã mở qua `MediaViewer` (in-app, có `InteractiveViewer` zoom + footer download), video qua `VideoViewer` (chewie). US2 chỉ **đảm bảo có nút "Tải về máy"** trong cả hai và mô hình nhất quán với PDF preview.

**Lý do**: Story 2 là "nhất quán trải nghiệm", không phải làm lại. Constitution IV — không over-engineer; tái dùng code đang chạy đúng.

**Điểm cần kiểm/bổ sung**:
- `MediaViewer._Footer` (chứa nút download) chỉ render khi `senderId` khác rỗng. Khi mở ảnh ở chế độ single (`MediaViewer.open`) với item tổng hợp `senderId = ''` → **không có footer → thiếu nút tải về**. Cần bổ sung nút tải về hoạt động cả ở chế độ single, hoặc luôn truyền context người gửi khi mở từ bubble.
- `VideoViewer`: xác nhận có nút tải về; nếu thiếu thì bổ sung (dùng `downloadFile`).

## R5 — Phân loại "xem nhanh được" vs "chỉ tải về"

**Quyết định**: Suy ra khả năng xem nhanh từ **mime là chính, đuôi file là phụ**:
- `image/*` → viewer ảnh (đã có).
- `video/*` → viewer video (đã có).
- `application/pdf` **hoặc** tên file kết thúc `.pdf` → PDF preview (mới).
- Còn lại (docx/xlsx/pptx/zip/…) → giữ hành vi tải về / mở app ngoài (FR-005).

**Lý do**: `contentType` backend đã tách image/video/file; trong nhóm `file` cần nhận diện thêm PDF. Mime chính xác hơn đuôi (đuôi có thể sai/thiếu), nhưng đuôi là lưới đỡ khi mime generic (`application/octet-stream`). Không magic string rải rác → gom vào một hàm/enum phân loại (Constitution I).

**Phương án đã cân nhắc**: chỉ dựa đuôi file — loại vì kém tin cậy; chỉ dựa mime — loại vì một số file mime generic.

## R6 — Điểm chèn logic & ranh giới module

**Quyết định**:
- Thêm màn **`DocumentViewer`** (feature `chat/widgets` hoặc `chat` con) render PDF + nút "Tải về máy".
- Sửa **`MessageBubbleFile._open`**: nếu attachment là PDF → refresh link → mở `DocumentViewer`; ngược lại giữ nguyên `downloadFile`.
- Hàm phân loại khả năng preview đặt cạnh model `Attachment` (thuộc về domain attachment, không phải `utils` chung — Constitution II).

**Lý do**: Thay đổi khu trú trong `features/chat` + `data/models/attachment.dart`, một chiều `features → data`, dễ xoá nếu bỏ tính năng (Constitution V).

## R7 — Xử lý lỗi & trạng thái tải

**Quyết định**: Trong `DocumentViewer`:
- Hiển thị spinner khi đang nạp trang đầu (FR-011).
- Link hết hạn/mất quyền: refresh trước khi mở; nếu vẫn 403 → thông báo "không có quyền xem tài liệu này" (FR-007); lỗi mạng → thông báo + nút "Thử lại" (FR-011).
- Render thất bại (file hỏng, nền tảng không hỗ trợ) → thông báo "không xem nhanh được" + nút "Tải về máy" (FR-008).

**Lý do**: Thỏa trực tiếp các edge case đã liệt kê trong spec; dùng `AppToast` theo quy ước dự án cho thông báo, màn viewer có empty/error state riêng.

## Tóm tắt phụ thuộc mới

| Thành phần | Thêm mới | Ghi chú |
|---|---|---|
| `pdfrx` (pub) | ✅ | Render PDF đa nền tảng |
| Cấu hình CORS bucket MinIO | ⚠️ (hạ tầng) | Cần cho Web; nếu không có → Web suy biến về tải-về |
| Backend / API | ❌ Không đổi | Tái dùng `refreshUrl` presigned |
