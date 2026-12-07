---
description: "Task list — Xem nhanh tài liệu Office (convert PDF nội bộ)"
---

# Tasks: Xem nhanh tài liệu Office (convert PDF nội bộ)

**Input**: Design documents from `/specs/020-office-pdf-preview/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/office-pdf-api.md](contracts/office-pdf-api.md)

**Tests**: Chạm boundary HTTP/DB → theo Constitution VI **bắt buộc** IT cho endpoint mới (happy + error paths). Convert client mock ở interface. Client có unit + widget test.

**Organization**: Nhóm theo user story (P1 → P2 → P3), sau các phase hạ tầng dùng chung.

## Path Conventions

- Backend: `chat-backend/src/main/java/com/example/chat/chat/attachment/`, resources `chat-backend/src/main/resources/`.
- Client: `chat_frontend/lib/...`, test `chat_frontend/test/...`.
- Infra: `docker-compose.dev.yml`, `docker-compose.prod.yml` ở root.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Dựng dịch vụ convert + cấu hình + migration làm nền cho mọi story.

- [x] T001 Thêm service `gotenberg` (image `gotenberg/gotenberg:8`, `restart: unless-stopped`, publish port dev) vào `docker-compose.dev.yml` theo khuôn mẫu service hiện có (default network); kiểm `curl http://localhost:<port>/health`.
- [x] T002 [P] Thêm service `gotenberg` vào `docker-compose.prod.yml` + env `APP_OFFICE_CONVERT_GOTENBERG_URL=http://gotenberg:3000` và `depends_on: gotenberg` cho service `backend`.
- [x] T003 [P] Thêm khối cấu hình `app.office-convert` vào `application.yml` (`gotenberg-url`, `timeout-seconds: 20`, `max-source-mb: 25`, `allowlist` mime/đuôi Office) và record `OfficeConvert` trong `config/AppProperties.java` (`@ConfigurationProperties`).
- [x] T004 Tạo migration `chat-backend/src/main/resources/db/migration/V44__attachment_pdf_rendition.sql` thêm cột `pdf_object_key varchar(255) NULL`, `pdf_status varchar(20) NOT NULL DEFAULT 'NONE'` (CHECK NONE/READY/FAILED), `pdf_generated_at timestamptz NULL` vào bảng `attachments`.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Entity, phân loại Office, boundary convert — cần trước khi làm story.

- [x] T005 Cập nhật `AttachmentEntity.java` thêm field `pdfObjectKey`, `pdfStatus` (enum `PdfStatus{NONE,READY,FAILED}`), `pdfGeneratedAt` map với cột V44.
- [x] T006 [P] Thêm helper phân loại Office (allowlist mime/đuôi doc/docx/xls/xlsx/ppt/pptx) trong `AttachmentService.java` (hoặc lớp nhỏ cùng package) — dùng cho endpoint kiểm 415 và đặt object key PDF (`pdf/{yyyy}/{MM}/{id}.pdf`).
- [x] T007 [P] Định nghĩa interface `OfficeConverter` (`byte[] convertToPdf(byte[] source, String filename)` ném lỗi phân biệt timeout vs convert-fail) trong package `chat/attachment` — boundary để mock trong test (Constitution III).

**Checkpoint**: Có entity + phân loại + boundary convert; chưa nối HTTP.

---

## Phase 3: User Story 1 — Xem nhanh Office lần đầu (Priority: P1) 🎯 MVP

**Goal**: Chạm Office lần đầu → backend convert → client xem PDF in-app; nút tải về = file gốc.

**Independent Test**: Gửi .docx, chạm ở phía người nhận → "đang chuẩn bị" → mở bản xem; bấm tải về ra .docx gốc.

- [x] T008 [US1] Impl `GotenbergConvertClient implements OfficeConverter` bằng `WebClient` (mẫu `CentrifugoClient`): POST multipart file tới `{gotenberg-url}/forms/libreoffice/convert`, áp `timeout-seconds`, map timeout/HTTP-lỗi thành exception phân biệt.
- [x] T009 [US1] Tạo `OfficePdfService.ensurePdf(attachmentId, userId)` tại `chat-backend/.../attachment/OfficePdfService.java`: kiểm tồn tại (404), `canUserAccess` (403), allowlist Office (415), size ≤ `max-source-mb` (413); nếu `pdf_status=NONE` → tải bytes gốc từ `StorageClient` → `OfficeConverter.convertToPdf` → `StorageClient.upload(pdfKey, bytes)` → set `pdf_object_key`/`pdf_status=READY`/`pdf_generated_at` → presign → trả `{status,url,expiresAt}`. Convert-fail → `FAILED` + 422; timeout → 504 (giữ NONE để lần sau thử lại).
- [x] T010 [US1] Thêm `PdfPreviewResponse(status,url,expiresAt)` vào `AttachmentDtos.java` và endpoint `GET /api/attachments/{id}/pdf` trong `AttachmentController.java` gọi `OfficePdfService.ensurePdf`, map lỗi qua `@RestControllerAdvice`/`ApiError` (403/404/413/415/422/504). Rate limit theo mẫu.
- [x] T011 [P] [US1] IT `AttachmentPdfPreviewIT.java` (Testcontainers, mock `OfficeConverter`): `.docx` của thành viên → 200 + url; non-member → 403; `.zip` → 415; convert ném lỗi → 422. `@DisplayName` tiếng Việt theo quy ước test repo.
- [x] T012 [US1] Client: thêm `PreviewKind.office` + nhận diện mime/đuôi Office trong `chat_frontend/lib/data/models/attachment.dart`; thêm `AttachmentRepository.preparePdf(id)` gọi `GET /api/attachments/{id}/pdf` trả url PDF.
- [x] T013 [US1] Tổng quát hoá `document_viewer.dart`: cho phép nguồn render là một `Future<String>` (link PDF chuẩn bị async) tách khỏi nguồn tải (attachment gốc); trạng thái "đang chuẩn bị" khi chờ. `MessageBubbleFile._open`: `office` → `DocumentViewer` office-mode (render link `preparePdf`, tải về = file gốc). Lỗi → thông báo + nút tải file gốc.
- [x] T014 [P] [US1] Client test: thêm case Office vào `attachment_preview_kind_test.dart` (docx/xlsx/pptx → office); widget test chạm bubble `.docx` → mở `DocumentViewer` office-mode (mock repo trả link).

**Checkpoint**: US1 chạy độc lập — Office xem nhanh được (MVP).

---

## Phase 4: User Story 2 — Mở lại tức thì nhờ cache (Priority: P2)

**Goal**: Đã convert 1 lần → mọi lần/mọi người mở sau đều nhanh, không convert lại; đồng thời không trùng.

**Independent Test**: Mở .docx hai lần + hai tài khoản → lần sau nhanh, log Gotenberg không có request mới.

- [x] T015 [US2] Trong `OfficePdfService`: nhánh `pdf_status=READY` → presign `pdf_object_key` trả ngay (bỏ qua convert). `pdf_status=FAILED` → 422 ngay. Đảm bảo không gọi `OfficeConverter` ở hai nhánh này.
- [x] T016 [US2] Dedupe convert đồng thời bằng khoá in-process theo `attachmentId` (vd `ConcurrentHashMap<String, Object>`/lock) trong `OfficePdfService` — hai request cùng lúc chỉ convert một lần, cùng nhận kết quả (FR-010).
- [x] T017 [P] [US2] IT bổ sung `AttachmentPdfPreviewIT`: gọi `/{id}/pdf` lần 2 khi đã READY → 200 và **verify `OfficeConverter` mock chỉ bị gọi 1 lần** (cache-hit); hai request song song → convert 1 lần (dedupe).

**Checkpoint**: Cache + dedupe hoạt động; tiết kiệm convert.

---

## Phase 5: User Story 3 — Không chuẩn bị được vẫn tải về (Priority: P3)

**Goal**: Thất bại/định dạng ngoài phạm vi → thông báo + tải file gốc, không treo.

**Independent Test**: .docx hỏng → 422 → client báo + nút tải gốc; .zip → không convert.

- [x] T018 [US3] Client `DocumentViewer` office-mode: xử lý mọi mã lỗi từ `preparePdf` (403 → "không có quyền xem"; 413/415/422/504/lỗi mạng → "không xem nhanh được") + nút "Tải về máy" (file gốc) + không treo (FR-007/FR-012).
- [x] T019 [P] [US3] Xác nhận `previewKindOf` để định dạng ngoài Office/PDF/ảnh/video là `downloadOnly` (không gọi `preparePdf`); thêm case test `.zip`/`.txt` không mở office-mode.
- [x] T020 [P] [US3] IT: file gốc vượt `max-source-mb` → 413; timeout convert (mock ném timeout) → 504. Xác nhận envelope lỗi đúng để client fallback.

---

## Phase 6: Polish & Cross-Cutting

**Purpose**: Dọn rác, tài liệu, kiểm đa nền tảng.

- [x] T021 Mở rộng GC dọn object PDF: khi attachment gốc bị purge/DELETED (`MessageGcJob`/`AttachmentGcJob`), xoá luôn `pdf_object_key` khỏi bucket (FR-011/SC-006). Thêm IT/unit cho nhánh dọn PDF.
- [x] T022 [P] `dart format .` + `flutter analyze` (client) và `./mvnw test` (backend) xanh; không warning mới.
- [ ] T023 Kiểm thử tay theo [quickstart.md](quickstart.md): US1/US2/US3 + edge (mất quyền, đồng thời, xoá gốc) trên mobile/desktop/web với Gotenberg dev chạy.

> **T023 còn treo — cần chạy service `gotenberg` + thiết bị/nền tảng thật.** Toàn
> bộ code + test tự động đã xong: BE compile sạch, `AttachmentPdfPreviewIT` (8),
> `OfficeFormatsTest` (3), `MessageGcJobTest` (+1 nhánh PDF) và các test attachment
> cũ đều xanh (Postgres+MinIO đang chạy, `OfficeConverter` mock — không cần
> Gotenberg thật cho test). FE `flutter analyze` sạch, unit+widget dispatch xanh.
> Smoke tay end-to-end với Gotenberg thật (convert docx/xlsx/pptx thật) chưa chạy
> được trong môi trường hiện tại.
- [x] T024 [P] Cập nhật `docs-app-chat/roadmap.md` + `docs-app-chat/api.md` (endpoint `GET /api/attachments/{id}/pdf`) cho feature 020.

---

## Dependencies & Execution Order

- **Phase 1 (Setup)** + **Phase 2 (Foundational)** trước mọi story. T004 (migration) trước T005 (entity). T007 (interface) trước T008 (impl).
- **US1 (P1)** = MVP: T008→T010 (backend) rồi T012→T013 (client); T011/T014 test.
- **US2 (P2)** nối vào `OfficePdfService` sau US1 (T015/T016 sửa cùng service → tuần tự với T009).
- **US3 (P3)** chủ yếu client + IT lỗi, sau US1.
- **Phase 6** cuối.

### Song song hoá
- T002, T003 [P] (khác file) sau/song song T001. T006, T007 [P]. T011, T014 [P]. T017, T020 [P]. Backend và client trong cùng story có thể chạy song song sau khi contract API cố định.

## Implementation Strategy
- **MVP = US1**: convert on-demand + xem in-app. Giao được giá trị chính.
- Tăng dần: US2 (cache/dedupe — hiệu năng & tải) → US3 (fallback bền vững) → Polish (GC, docs).

## Tổng quan

| Nhóm | Số task |
|---|---|
| Setup | 4 (T001–T004) |
| Foundational | 3 (T005–T007) |
| US1 (P1, MVP) | 7 (T008–T014) |
| US2 (P2) | 3 (T015–T017) |
| US3 (P3) | 3 (T018–T020) |
| Polish | 4 (T021–T024) |
| **Tổng** | **24** |
