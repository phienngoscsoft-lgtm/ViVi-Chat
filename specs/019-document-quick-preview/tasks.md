---
description: "Task list — Xem nhanh tài liệu đính kèm trong app"
---

# Tasks: Xem nhanh tài liệu đính kèm trong app

**Input**: Design documents from `/specs/019-document-quick-preview/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/preview-dispatch.md](contracts/preview-dispatch.md)

**Tests**: Feature thuần UI client. Test bắt buộc ở **biên hành vi**: unit test hàm phân loại `previewKindOf` (logic quyết định) và widget test dispatch khi chạm bubble (đúng viewer / đúng luồng tải về). Không có boundary HTTP/DB mới.

**Organization**: Nhóm theo user story (P1 → P2 → P3) để triển khai & test độc lập.

## Path Conventions

- Frontend Flutter: `chat_frontend/lib/...`, test tại `chat_frontend/test/...`.
- Không thay đổi backend.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Thêm phụ thuộc và điểm mở rộng dùng chung cho các story.

- [x] T001 Thêm `pdfrx` vào `chat_frontend/pubspec.yaml` (nhóm dependencies, kèm comment "Feature 019 — render PDF xem nhanh đa nền tảng") rồi chạy `flutter pub get`.
- [ ] T002 [P] Kiểm tra cấu hình nền tảng cho `pdfrx`: xác nhận web build ok (WASM PDFium) và desktop/macOS entitlements mạng đã bật; ghi chú vào `specs/019-document-quick-preview/quickstart.md` nếu cần bước cấu hình.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Hàm phân loại khả năng xem nhanh — nền tảng cho mọi dispatch. MUST xong trước các story.

- [x] T003 Thêm enum `PreviewKind { image, video, pdf, downloadOnly }` và hàm thuần `previewKindOf(Attachment)` vào `chat_frontend/lib/data/models/attachment.dart` theo quy tắc mime-chính-đuôi-phụ trong [contracts/preview-dispatch.md](contracts/preview-dispatch.md) (C1–C8). Không magic string — gom hằng mime/đuôi.
- [x] T004 [P] Unit test `previewKindOf` phủ C1–C8 tại `chat_frontend/test/data/attachment_preview_kind_test.dart` (image/video/pdf-by-mime/pdf-by-extension/docx/zip/txt/unknown).

**Checkpoint**: Có thể phân loại mọi attachment thành 4 nhóm, test xanh.

---

## Phase 3: User Story 1 — Xem nhanh PDF trong app (Priority: P1) 🎯 MVP

**Goal**: Chạm PDF → mở `DocumentViewer` in-app (cuộn/zoom), có nút "Tải về máy", không tự lưu file.

**Independent Test**: Gửi 1 PDF, chạm ở phía người nhận → nội dung hiện trong app, cuộn/zoom được, không có file lưu vào máy; bấm "Tải về máy" thì mới lưu.

- [x] T005 [US1] Tạo màn `DocumentViewer` tại `chat_frontend/lib/features/chat/widgets/document_viewer.dart`: `ConsumerStatefulWidget` với static `open(context, attachment)`; render PDF bằng `pdfrx` (`PdfViewer.uri`) từ URL đã refresh; header có tiêu đề (tên file) + nút đóng.
- [x] T006 [US1] Trong `DocumentViewer`, refresh link presigned qua `ref.read(attachmentRepositoryProvider).refreshUrl(id)` trước khi nạp (FR-006); quản lý state `loading/ready/forbidden/error` theo [data-model.md](data-model.md).
- [x] T007 [US1] Thêm nút "Tải về máy" trong `DocumentViewer` gọi `downloadFile(url, filename: attachment.name, context: context)` (tái dùng `services/file_downloader.dart`) + phản hồi `AppToast` (FR-002).
- [x] T008 [US1] Xử lý lỗi trong `DocumentViewer`: 403/mất quyền → thông báo "Không có quyền xem tài liệu này" (FR-007); lỗi mạng → thông báo + nút "Thử lại" (FR-011); render thất bại → thông báo "Không xem nhanh được" + nút "Tải về máy" (FR-008); spinner khi đang nạp (FR-011).
- [x] T009 [US1] Sửa `MessageBubbleFile._open` tại `chat_frontend/lib/features/chat/widgets/message_bubble_file.dart`: nếu `previewKindOf(attachment) == pdf` → refresh link → `DocumentViewer.open`; ngược lại giữ nguyên `downloadFile`. Cập nhật comment doc của class cho khớp hành vi mới (bỏ mô tả "mở qua url_launcher" cũ).
- [x] T010 [P] [US1] Đổi icon phụ trên thẻ file khi là PDF: gợi ý "xem nhanh" thay vì chỉ icon download (vd thêm icon `visibility`/`open_in_full` cho PDF) tại `message_bubble_file.dart` — không gây hiểu nhầm cho định dạng downloadOnly.
- [x] T011 [P] [US1] Widget test `chat_frontend/test/features/chat/message_bubble_file_test.dart`: chạm bubble PDF (mime `application/pdf`) → mở `DocumentViewer`; chạm bubble `.docx` → KHÔNG mở viewer (đi luồng tải về). Mock `AttachmentRepository` bằng `mocktail`.

**Checkpoint**: US1 chạy độc lập — PDF xem nhanh được, đủ MVP.

---

## Phase 4: User Story 2 — Ảnh & video nhất quán (Priority: P2)

**Goal**: Ảnh/video mở in-app (đã có) và đảm bảo có nút "Tải về máy" nhất quán; mặc định không tự lưu.

**Independent Test**: Chạm 1 ảnh và 1 video → mở viewer in-app, mỗi cái có nút "Tải về máy" hoạt động.

- [x] T012 [US2] Đảm bảo nút "Tải về máy" trong `chat_frontend/lib/features/chat/widgets/media_viewer.dart` hiển thị cả ở chế độ single (`MediaViewer.open`) — hiện `_Footer` (chứa nút download) chỉ hiện khi `senderId` khác rỗng (research R4). Thêm nút tải về tối thiểu cho chế độ single mà không phá layout gallery.
- [x] T013 [P] [US2] Kiểm tra `chat_frontend/lib/features/chat/widgets/video_viewer.dart`: nếu chưa có nút "Tải về máy" thì thêm, gọi `downloadFile` với attachment hiện tại (FR-004).
- [x] T014 [P] [US2] Rà lại dispatch trong `message_bubble.dart`: xác nhận `contentType == 'image'` và `'video'` đã mở đúng viewer in-app (không hồi quy); cập nhật comment "Tap → mở qua url_launcher" cũ ở nhánh file cho khớp thực tế.

**Checkpoint**: Ba loại xem-nhanh-được (PDF, ảnh, video) đều: mặc định xem nhanh + có nút tải về.

---

## Phase 5: User Story 3 — Định dạng không xem nhanh vẫn tải về gọn gàng (Priority: P3)

**Goal**: docx/xlsx/pptx/zip… giữ tải về / mở app ngoài, không gợi ý sai là xem nhanh được.

**Independent Test**: Chạm 1 `.docx` → đi luồng tải về như trước; thẻ file không có dấu hiệu "xem nhanh".

- [x] T015 [US3] Xác nhận nhánh `downloadOnly` trong `message_bubble_file.dart` giữ đúng hành vi `downloadFile` hiện tại (share/lưu/blob) sau khi thêm nhánh PDF ở T009 — không hồi quy (FR-005).
- [x] T016 [P] [US3] Đảm bảo affordance thẻ file phân biệt PDF (có gợi ý xem nhanh từ T010) vs downloadOnly (chỉ icon download) — không để downloadOnly trông như xem nhanh được (US3 acceptance #2).
- [x] T017 [P] [US3] Bổ sung case widget test cho `downloadOnly` (vd `.zip`) tại `message_bubble_file_test.dart`: chạm → gọi luồng tải về, KHÔNG mở `DocumentViewer`.

**Checkpoint**: Toàn bộ ma trận dispatch (C1–C8) hoạt động đúng, không hồi quy.

---

## Phase 6: Polish & Cross-Cutting

**Purpose**: Hoàn thiện, kiểm đa nền tảng, tài liệu.

- [x] T018 [P] Chạy `dart format .` trong `chat_frontend` và `flutter analyze` — 0 lỗi/không warning mới.
- [ ] T019 Kiểm thử tay đa nền tảng theo [quickstart.md](quickstart.md): US1/US2/US3 + edge cases (link hết hạn, mất quyền, mất mạng) trên mobile, desktop; web kiểm với CORS bucket bật (hoặc xác nhận suy biến về tải-về nếu không bật — FR-010).
- [x] T020 [P] Cập nhật `docs-app-chat/roadmap.md` đánh dấu tính năng xem nhanh tài liệu (feature 019) và ghi giới hạn giai đoạn 1 (Office chưa preview).

> **T002 & T019 còn treo — cần thiết bị/nền tảng thật.** Phần code đã xong và
> `flutter analyze` sạch (chỉ còn issue cũ ngoài feature). T002 (build web WASM
> PDFium + entitlements desktop) và T019 (kiểm thử tay đa nền tảng + CORS bucket)
> phải chạy trên máy Android/iOS/desktop/trình duyệt thật — chưa thực hiện được
> trong môi trường hiện tại. Xem [quickstart.md](quickstart.md).

---

## Dependencies & Execution Order

- **Phase 1 (Setup)** → **Phase 2 (Foundational)** phải xong trước mọi story.
- **US1 (P1)** phụ thuộc T003 (`previewKindOf`) và T001 (`pdfrx`). Là MVP — làm trước.
- **US2 (P2)** độc lập US1 (chỉ chạm ảnh/video viewer sẵn có); có thể làm song song sau Foundational.
- **US3 (P3)** phụ thuộc T009 (nhánh PDF đã tách) để xác nhận nhánh downloadOnly không hồi quy.
- **Phase 6** sau khi các story xong.

### Song song hoá

- T002 ∥ (sau T001). T004 ∥ T003-completion. Trong US1: T010, T011 [P] sau khi T005–T009 tạo xong khung. US2 và US3 phần lớn [P] vì chạm file khác nhau.

## Implementation Strategy

- **MVP = US1** (PDF preview) — giao được ngay giá trị lớn nhất khách hàng yêu cầu.
- Tăng dần: US2 (nhất quán ảnh/video) → US3 (đảm bảo không hồi quy downloadOnly) → Polish.

## Tổng quan

| Nhóm | Số task |
|---|---|
| Setup | 2 (T001–T002) |
| Foundational | 2 (T003–T004) |
| US1 (P1, MVP) | 7 (T005–T011) |
| US2 (P2) | 3 (T012–T014) |
| US3 (P3) | 3 (T015–T017) |
| Polish | 3 (T018–T020) |
| **Tổng** | **20** |
