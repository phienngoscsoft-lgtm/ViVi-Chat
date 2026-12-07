# Implementation Plan: Xem nhanh tài liệu đính kèm trong app

**Branch**: `019-document-quick-preview` | **Date**: 2026-07-17 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/019-document-quick-preview/spec.md`

## Summary

Đảo hành vi mặc định khi chạm tài liệu trong khung chat: thay vì tải thẳng về máy, mở **xem nhanh in-app** cho các định dạng hỗ trợ (giai đoạn 1: **PDF, ảnh, video**), với nút "Tải về máy" là hành động tùy chọn. Định dạng khác (docx/xlsx/…) giữ nguyên tải về.

Cách tiếp cận: thêm màn `DocumentViewer` render PDF bằng `pdfrx` (đa nền tảng); thêm hàm phân loại `previewKindOf` cạnh model `Attachment`; sửa dispatch trong `MessageBubbleFile` để mở preview khi là PDF. Ảnh/video đã có viewer in-app (`MediaViewer`/`VideoViewer`) — chỉ bổ sung/đảm bảo nút tải về nhất quán. Backend không đổi (tái dùng link presigned qua `AttachmentRepository.refreshUrl`).

## Technical Context

**Language/Version**: Dart 3.11+ / Flutter 3.x (chỉ frontend `chat_frontend`)

**Primary Dependencies**: `pdfrx` (mới — render PDF đa nền tảng); tái dùng `flutter_riverpod`, `http`, `path_provider`, `share_plus`, `file_picker`, `cached_network_image`, `chewie`/`video_player` đã có.

**Storage**: Không đổi. File nằm ở MinIO, truy cập qua presigned GET ngắn hạn (TTL 15 phút) do backend cấp — không thêm bảng/migration.

**Testing**: `flutter test` + `mocktail`. Unit test hàm phân loại; widget test dispatch chạm bubble.

**Target Platform**: iOS, Android, Web, macOS, Windows, Linux (FR-010).

**Project Type**: Mobile/desktop/web app (Flutter) — thay đổi thuần client.

**Performance Goals**: Trang đầu PDF hiển thị < 3s với file thường + mạng ổn định (SC-003).

**Constraints**: Không ghi file vào bộ nhớ người dùng khi chỉ xem (SC-002/FR-009); suy biến an toàn về tải-về nếu nền tảng không render được (FR-010); trên Web phụ thuộc CORS bucket (xem research R3).

**Scale/Scope**: ~1 màn mới (`DocumentViewer`), 1 hàm phân loại, sửa 1 điểm dispatch, kiểm 2 viewer sẵn có. Nhỏ, khu trú trong `features/chat` + `data/models`.

## Constitution Check

*GATE: Phải đạt trước Phase 0. Tái kiểm sau Phase 1.*

| Nguyên tắc | Đánh giá |
|---|---|
| I. Code rõ ràng | ✅ Hàm phân loại có tên nói ý đồ (`previewKindOf`), không magic string (gom mime/đuôi vào enum + hàm). Màn viewer tách state loading/ready/error rõ. |
| II. Separation of concerns | ✅ Phân loại đặt cạnh domain `Attachment` (không `utils` chung); viewer trong `features/chat`; phụ thuộc một chiều `features → data`. Widget không gọi `http` trực tiếp — qua `AttachmentRepository`. |
| III. Dễ mở rộng | ✅ `PreviewKind` mở rộng bằng thêm nhánh (office/text sau này) không sửa nơi gọi (Open/Closed). Tái dùng `downloadFile`/`refreshUrl` sẵn có. |
| IV. Không over-engineer | ✅ Không làm lại ảnh/video; chỉ thêm cái thực sự thiếu (PDF). Không thêm abstraction chưa cần. |
| V. Dễ xoá | ✅ Bỏ tính năng = xoá `DocumentViewer` + revert 1 nhánh trong `_open` + gỡ `pdfrx`. Không lan sang backend. |
| VI. Test ở biên | ✅ Unit test phân loại + widget test dispatch (biên UI). |
| VII. Bảo mật | ✅ Không log link/PII; tái dùng kiểm quyền membership của backend qua presigned (403 → thông báo thân thiện). |

**Kết luận**: PASS, không có vi phạm cần justify → mục Complexity Tracking để trống.

## Project Structure

### Documentation (this feature)

```text
specs/019-document-quick-preview/
├── plan.md              # File này
├── spec.md              # Đã có
├── research.md          # R1–R7 + phụ thuộc
├── data-model.md        # PreviewKind + state DocumentViewer (không lưu trữ)
├── quickstart.md        # Kịch bản kiểm thử tay + tự động
├── contracts/
│   └── preview-dispatch.md   # Contract hành vi dispatch khi chạm
└── tasks.md             # (tạo ở bước /speckit-tasks)
```

### Source Code (repository root)

```text
chat_frontend/
├── pubspec.yaml                              # + pdfrx
└── lib/
    ├── data/models/
    │   └── attachment.dart                   # + previewKindOf / PreviewKind (cạnh model)
    ├── features/chat/widgets/
    │   ├── message_bubble_file.dart          # SỬA _open: PDF → DocumentViewer; khác → downloadFile
    │   ├── document_viewer.dart              # MỚI — màn xem nhanh PDF + nút "Tải về máy"
    │   ├── media_viewer.dart                 # đảm bảo nút tải về ở chế độ single (ảnh)
    │   └── video_viewer.dart                 # đảm bảo nút "Tải về máy"
    └── ...
test/ (chat_frontend)
├── data/attachment_preview_kind_test.dart    # MỚI — unit test previewKindOf (C1–C8)
└── features/chat/message_bubble_file_test.dart # MỚI — widget test dispatch
```

**Structure Decision**: Bám cấu trúc Flutter hiện có (`features/chat/widgets`, `data/models`). Không tạo thư mục/lớp trừu tượng mới. Thay đổi backend: **không có**.

## Phase tóm tắt

- **Phase 0 (research.md)**: chốt `pdfrx`, nguồn URL presigned, rủi ro CORS web, tái dùng ảnh/video, quy tắc phân loại, xử lý lỗi. ✅ Xong.
- **Phase 1 (design)**: `data-model.md` (PreviewKind + state viewer), `contracts/preview-dispatch.md` (bảng dispatch + hành vi viewer), `quickstart.md` (kịch bản test). ✅ Xong.
- **Phase 2 (/speckit-tasks)**: sinh tasks theo 3 user story (P1 PDF → P2 ảnh/video → P3 downloadOnly) + task phụ thuộc `pdfrx` và test.

## Rủi ro & giảm thiểu

| Rủi ro | Giảm thiểu |
|---|---|
| CORS chặn fetch PDF trên Web | Bật CORS bucket MinIO (quickstart); nếu không → Web suy biến về tải-về (FR-010). |
| `pdfrx` render lỗi trên một nền tảng cụ thể | Bắt lỗi render → thông báo + nút "Tải về máy" (FR-008); không màn trắng. |
| Ảnh single-mode thiếu nút tải về (`MediaViewer` footer ẩn khi senderId rỗng) | Bổ sung nút tải về hoạt động cả chế độ single (research R4). |
| File PDF rất lớn làm chậm/nặng RAM | Dùng nạp theo URL/range của `pdfrx` thay vì tải hết bytes (research R2). |

## Complexity Tracking

Không có vi phạm Constitution cần justify.
