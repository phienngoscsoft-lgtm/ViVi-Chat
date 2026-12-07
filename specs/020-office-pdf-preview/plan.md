# Implementation Plan: Xem nhanh tài liệu Office (convert PDF nội bộ)

**Branch**: `020-office-pdf-preview` | **Date**: 2026-07-17 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/020-office-pdf-preview/spec.md`

## Summary

Cho phép xem nhanh in-app các tài liệu Office (doc/docx/xls/xlsx/ppt/pptx) bằng cách **máy chủ chuyển đổi sang PDF trong hạ tầng nội bộ** (Gotenberg/LibreOffice), **cache** bản PDF vào MinIO, rồi client xem bằng `DocumentViewer` của feature 019. Convert theo yêu cầu (on-demand) + đồng bộ có timeout + dedupe; giữ nút "Tải về máy" tải file gốc; mọi thất bại fallback về tải file gốc. Backend gọi Gotenberg qua HTTP nội bộ, không để dữ liệu ra bên thứ ba.

## Technical Context

**Language/Version**: Java 17 / Spring Boot 3.3.5 (backend); Dart 3.11+/Flutter 3.x (client).

**Primary Dependencies**: **Gotenberg 8** (service mới trong compose, không phải dependency Maven); backend gọi bằng `WebClient` (mẫu `CentrifugoClient`). Client tái dùng `pdfrx` (đã thêm ở 019) — không thêm package.

**Storage**: MinIO bucket `chat-attachments` (thêm object `pdf/...`); Postgres bảng `attachments` + 3 cột mới (migration Flyway **V44**).

**Testing**: Backend JUnit 5 + MockMvc + Testcontainers (mock convert client ở interface). Client `flutter test` + `mocktail`.

**Target Platform**: iOS/Android/Web/desktop (client chỉ xem PDF → tái dùng 019).

**Project Type**: Web app (backend Spring Boot + client Flutter) + service phụ trợ (Gotenberg).

**Performance Goals**: Mở lần sau (đã cache) < 3s (SC-002); lần đầu (convert) < 15s hoặc lỗi + mời tải (SC-003).

**Constraints**: Nội dung tài liệu KHÔNG rời hạ tầng nội bộ (FR-002/SC-004); convert có timeout + giới hạn kích thước (FR-009); idempotent khi mở đồng thời (FR-010); dọn PDF khi gốc bị xoá (FR-011).

**Scale/Scope**: Backend single-instance (khớp các `@Scheduled` job hiện có) → dedupe bằng khoá in-process. Thêm 1 endpoint, 1 convert client, 1 migration, mở rộng GC. Client: thêm `PreviewKind.office` + office-mode cho `DocumentViewer`.

## Constitution Check

*GATE: Phải đạt trước Phase 0. Tái kiểm sau Phase 1.*

| Nguyên tắc | Đánh giá |
|---|---|
| I. Code rõ ràng | ✅ Tên nói ý đồ (`OfficePdfService.ensurePdf`, `previewKindOf`); trạng thái `pdf_status` enum; timeout/limit qua config, không magic number. |
| II. Separation of concerns | ✅ Backend: Controller (nhận HTTP) → `OfficePdfService` (orchestration convert/cache) → `GotenbergConvertClient` (boundary HTTP) → `StorageClient`/repo. Không lộ entity. Nằm trong package `chat/attachment`. Client: `features → data`. |
| III. Dễ mở rộng | ✅ Convert client sau facade interface (`OfficeConverter`) — đổi công cụ chỉ thêm impl. Config hoá url/timeout/limit/allowlist. `pdf_status` mở đường cho rendition khác. |
| IV. Không over-engineer | ✅ Không tạo bảng rendition riêng (dùng cột); không job async/polling (đồng bộ đủ cho quy mô); không advisory lock (single-instance). Ghi chú hướng nâng cấp thay vì làm sớm. |
| V. Dễ xoá | ✅ Bỏ tính năng = xoá endpoint + service + cột (migration) + gỡ service compose + revert dispatch client. Không lan sang luồng gửi tin. |
| VI. Test ở biên | ✅ Endpoint mới có IT happy + error paths (403/415/422/cache-hit). Convert client mock. Client có unit + widget test. |
| VII. Bảo mật | ✅ Tái dùng `canUserAccess` (403). Không log nội dung tài liệu/PII. Nội dung chỉ đi nội bộ (FR-002). SSRF không phát sinh (URL Gotenberg từ config, không từ input người dùng). |

**Kết luận**: PASS. Complexity Tracking để trống.

## Project Structure

### Documentation (this feature)

```text
specs/020-office-pdf-preview/
├── plan.md · spec.md · research.md · data-model.md · quickstart.md
├── contracts/office-pdf-api.md
└── tasks.md            # (tạo ở /speckit-tasks)
```

### Source Code (repository root)

```text
docker-compose.dev.yml                 # + service gotenberg
docker-compose.prod.yml                # + service gotenberg (+ env backend)

chat-backend/src/main/java/com/example/chat/chat/attachment/
├── AttachmentController.java           # + GET /api/attachments/{id}/pdf
├── OfficePdfService.java               # MỚI — ensurePdf: kiểm quyền/allowlist/size,
│                                       #        cache-hit, dedupe, convert, lưu, presign
├── OfficeConverter.java                # MỚI — interface boundary convert
├── GotenbergConvertClient.java         # MỚI — impl WebClient POST multipart, timeout
├── AttachmentEntity.java               # + pdf_object_key / pdf_status / pdf_generated_at
├── AttachmentService.java              # (đọc) helper phân loại Office + presign PDF key
├── AttachmentGcJob.java / MessageGcJob # + dọn object pdf khi gốc bị purge
└── AttachmentDtos.java                 # + PdfPreviewResponse(status,url,expiresAt)

chat-backend/src/main/resources/
├── application.yml                     # + app.office-convert.{gotenberg-url,timeout-seconds,max-source-mb,allowlist}
└── db/migration/V44__attachment_pdf_rendition.sql   # MỚI

chat-backend/.../config/AppProperties.java           # + OfficeConvert record

chat_frontend/lib/
├── data/models/attachment.dart         # + PreviewKind.office + nhận diện mime/đuôi Office
├── data/attachment_repository.dart     # + preparePdf(id) → gọi GET /{id}/pdf
└── features/chat/widgets/
    ├── message_bubble_file.dart         # dispatch office → DocumentViewer office-mode
    └── document_viewer.dart             # tổng quát hoá: nguồn render (Future url) tách nguồn tải (gốc)

test: backend AttachmentPdfPreviewIT + OfficePdfServiceTest; client attachment_preview_kind_test (+office) + message_bubble_file_test (+office dispatch)
```

**Structure Decision**: Bám package theo nghiệp vụ (`chat/attachment`) và cấu trúc client 019. Không thêm module/tầng trừu tượng mới ngoài 1 interface `OfficeConverter` (có nhu cầu thay công cụ).

## Phase tóm tắt

- **Phase 0 (research.md)**: chốt Gotenberg, on-demand+cache, đồng bộ+timeout, dedupe in-process, lưu cột PDF + GC, cấp link PDF tách link gốc, giới hạn tài nguyên, dispatch client. ✅ Xong.
- **Phase 1 (design)**: `data-model.md` (cột V44 + máy trạng thái + PreviewKind.office), `contracts/office-pdf-api.md` (endpoint + mã lỗi), `quickstart.md`. ✅ Xong.
- **Phase 2 (/speckit-tasks)**: sinh tasks theo 3 user story (P1 convert+xem lần đầu → P2 cache/dedupe → P3 fallback) + hạ tầng (Gotenberg compose, migration, config) + test.

## Rủi ro & giảm thiểu

| Rủi ro | Giảm thiểu |
|---|---|
| LibreOffice/Gotenberg ngốn RAM, cold start | Container riêng giới hạn tài nguyên; cache để convert 1 lần; timeout chặn treo. |
| Convert đồng bộ giữ thread lâu | Timeout ngắn (~20s) + giới hạn size; hướng nâng cấp async ghi trong research nếu tải cao. |
| Convert đồng thời trùng | Khoá in-process theo attachmentId + `pdf_status` DB (FR-010). |
| Rò rỉ nội dung tin đã xoá | GC xoá object PDF khi gốc purge; endpoint kiểm `canUserAccess` + status (FR-011/SC-006). |
| Môi trường thiếu Gotenberg | Endpoint trả lỗi → client fallback tải file gốc (FR-012/SC-005). |
| Sai lệch layout bản convert | Chấp nhận ở mức xem nhanh; người cần bản chuẩn tải file gốc (Assumptions). |

## Complexity Tracking

Không có vi phạm Constitution cần justify.
