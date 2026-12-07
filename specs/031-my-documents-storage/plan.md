# Implementation Plan: My Documents đợt 2 — dung lượng, lưu tạm và dọn dẹp

**Branch**: `031-my-documents-storage` | **Date**: 2026-08-02 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/031-my-documents-storage/spec.md`

## Summary

Biến nhãn diện lưu trữ mà đợt 1 đã ghi sẵn thành hành vi thật: đo được dung lượng kho, dọn được thứ chiếm chỗ, và không chặn người dùng khi kho đầy.

Trục kỹ thuật của đợt này là **một bảng mới `my_document_items`** — mỗi dòng là một nội dung có tệp trong kho, mang kích thước, loại, diện lưu trữ và mốc hết hạn. Ba năng lực của spec đều đọc từ bảng đó: dung lượng là một phép `SUM`, màn dọn dẹp là một phép `ORDER BY size_bytes DESC`, lưu tạm là một cột cộng một job.

Đợt này **sửa lại một lựa chọn của đợt 1**: hai cột `storage_class` + `expires_at` nằm trên `attachments` bị gỡ, vì tệp trong kho dùng chung với tin gốc ở hội thoại khác nên nhãn đặt ở đó sẽ làm hỏng dữ liệu ngoài kho khi hết hạn. Lý do đầy đủ ở [research.md](research.md) R1 — đây là điểm cần đọc trước tiên khi review.

Cách tiếp cận xuyên suốt, giống đợt 1: **không dựng module quản lý tệp mới**. Đường xoá đi qua `MessagePurgeService` đã có; quy tắc "chỉ xoá tệp khi hết tham chiếu" tách từ `MessageGcJob` ra dùng chung; kênh realtime, guard truy cập và package `chat/mydocuments/` đều là của đợt 1.

## Technical Context

**Language/Version**: Java 17 (backend) · Dart 3.x / Flutter 3.x (frontend)

**Primary Dependencies**: Spring Boot 3.3.5, Flyway, PostgreSQL 15/16, Centrifugo v6, MinIO; Riverpod, go_router, `package:http`, `centrifuge`

**Storage**: PostgreSQL (mục kho, tin nhắn, attachment metadata) · MinIO (tệp)

**Testing**: JUnit 5 + MockMvc + AssertJ + Testcontainers Postgres (backend) · `flutter test` + mocktail (frontend)

**Target Platform**: Web, macOS/Windows desktop, iOS/Android

**Performance Goals**: Truy vấn dung lượng ≤ 200ms với kho 1.000 mục; màn dọn dẹp tải trang đầu ≤ 1s; xoá phản ánh sang thiết bị khác ≤ 3s (SC-003, SC-007)

**Constraints**: Không bao giờ từ chối lưu vì hết dung lượng (FR-010); không xoá tệp còn tin khác tham chiếu (FR-015, FR-024); không phát sinh push (FR-027)

**Scale/Scope**: Quy mô cá nhân — hạn mức mặc định 5GB/người (2026-08-10, trước đó 100MB), hàng trăm tới hàng nghìn mục mỗi kho

## Constitution Check

*GATE: Phải qua trước Phase 0. Kiểm lại sau Phase 1.*

| Nguyên tắc | Đánh giá | Ghi chú |
|---|---|---|
| I. Code dễ đọc | ✅ | Tên theo nghiệp vụ: `MyDocumentsStorageService`, `MyDocumentsStorageClassifier`, `MyDocumentsExpiryJob`. Hạn mức/ngưỡng/TTL là cấu hình có tên, không magic number. |
| II. Module theo nghiệp vụ | ✅ | Toàn bộ phần mới nằm trong `chat/mydocuments/` (backend) và `features/chat/my_documents/` (frontend). Sửa ngoài package chỉ ở 4 file, liệt kê đủ ở Project Structure. |
| III. Dễ mở rộng | ✅ | Hạn mức, ngưỡng cảnh báo, TTL, cron đều qua `AppProperties` + env. Xoá và dọn hết hạn dùng chung một đường, thêm nguồn xoá mới không phải viết lại quy tắc. |
| IV. Không over-engineer | ⚠️ | Hai mục ở Complexity Tracking: tách lõi dọn tệp khỏi `MessageGcJob`, và gỡ hai cột `attachments` của đợt 1. |
| V. Bảo mật | ✅ | Mọi endpoint suy kho từ JWT, không nhận `userId`; xoá kiểm quyền sở hữu từng mục. Không thêm secret, không log tên tệp. |
| VI. Test ở biên | ✅ | Bốn endpoint mới đều có IT (happy + error). Năm rủi ro ở phụ lục [research.md](research.md) là test bắt buộc. `@DisplayName` tiếng Việt, trace `// FR-xxx`. |
| VII. Vietnamese-first | ✅ | Spec/plan/test tiếng Việt; nhãn "My Documents" giữ tiếng Anh theo 030 FR-003. |

**Kết luận**: qua gate, hai mục ghi nhận ở Complexity Tracking.

**Kiểm lại sau Phase 1**: thiết kế không phát sinh vi phạm mới. Bảng mới nằm gọn trong module và xoá được bằng một `DROP TABLE` (Nguyên tắc V — chọn cách dễ xoá).

## Project Structure

### Documentation (this feature)

```text
specs/031-my-documents-storage/
├── plan.md                  # File này
├── research.md              # Phase 0 — 7 quyết định kỹ thuật (R1 là quyết định nặng nhất)
├── data-model.md            # Phase 1 — bảng mới, bất biến, vòng đời một mục
├── quickstart.md            # Phase 1 — cách chạy & kiểm thử tay
├── contracts/
│   ├── my-documents-storage-api.yaml   # 4 endpoint REST
│   └── realtime-events.md              # 2 sự kiện + mở rộng payload tin trong kho
├── checklists/
│   └── requirements.md
└── tasks.md                 # Phase 2 — do /speckit-tasks sinh
```

### Source Code (repository root)

```text
chat-backend/src/main/java/com/example/chat/
├── chat/
│   ├── mydocuments/                          # Package của đợt 1, mở rộng
│   │   ├── MyDocumentsStorageController.java     # MỚI — 4 endpoint dung lượng/dọn dẹp
│   │   ├── MyDocumentsStorageService.java        # MỚI — usedBytes + phân rã + trạng thái
│   │   ├── MyDocumentsCleanupService.java        # MỚI — liệt kê, xoá hàng loạt, giữ dài hạn
│   │   ├── MyDocumentsStorageClassifier.java     # MỚI — quyết định PERMANENT / TEMPORARY
│   │   ├── MyDocumentsExpiryJob.java             # MỚI — dọn hết hạn + dọn dòng mồ côi
│   │   ├── MyDocumentsItemEntity.java            # MỚI
│   │   ├── MyDocumentsItemRepository.java        # MỚI
│   │   ├── MyDocumentsItemWriter.java            # MỚI — điểm duy nhất sinh dòng item
│   │   ├── MyDocumentsMessageService.java        # SỬA — ghi item khi gửi thẳng vào kho
│   │   ├── MyDocumentsSaveService.java           # SỬA — ghi item khi lưu từ hội thoại khác
│   │   └── MyDocumentsDtos.java                  # SỬA — DTO dung lượng & dọn dẹp
│   ├── attachment/
│   │   ├── AttachmentReferenceCleaner.java   # MỚI — lõi "chỉ xoá object khi hết tham chiếu"
│   │   └── AttachmentEntity.java             # SỬA — gỡ storageClass + expiresAt
│   ├── conversation/media/ConversationMediaService.java  # SỬA — payload kho mang diện lưu trữ
│   └── message/MessageGcJob.java             # SỬA — dùng AttachmentReferenceCleaner
├── config/AppProperties.java                 # SỬA — thêm record MyDocuments
└── resources/
    ├── application.yml                       # SỬA — app.my-documents.*
    └── db/migration/
        ├── V52__my_document_items.sql        # MỚI — bảng + index + backfill
        └── V53__drop_attachment_storage_class.sql  # MỚI

chat_frontend/lib/
├── data/
│   ├── my_documents_repository.dart          # SỬA — 4 lời gọi mới
│   └── models/
│       ├── my_documents_storage.dart         # MỚI — model dung lượng + mục dọn dẹp
│       └── message.dart                      # SỬA — storageClass + expiresAt
├── features/chat/my_documents/
│   ├── storage_usage_card.dart               # MỚI — thanh dung lượng + cảnh báo
│   ├── documents_cleanup_screen.dart         # MỚI — màn dọn dẹp
│   ├── temporary_badge.dart                  # MỚI — nhãn "còn N ngày"
│   └── my_documents_tab_bar.dart             # SỬA — lối vào màn dọn dẹp
├── features/chat/info/
│   ├── storage_screen.dart                   # SỬA — nhãn lưu tạm trên ô nội dung
│   └── conversation_info_panel.dart          # SỬA — thẻ dung lượng trong panel kho (desktop)
├── features/chat/global_chat_listener.dart   # SỬA — nghe 2 sự kiện kho
└── core/router.dart                          # SỬA — route màn dọn dẹp

.env.example                                  # SỬA — 4 biến mới
docs-app-chat/api.md                          # SỬA — 4 endpoint mới
```

**Structure Decision**: giữ nguyên ranh giới của đợt 1 — backend gom vào package nghiệp vụ `chat/mydocuments/`, frontend gom vào `features/chat/my_documents/`. Màn dọn dẹp là màn **riêng**, không nhồi vào `storage_screen.dart` (đã 980 dòng, tổ chức theo trục thời gian trong khi màn dọn dẹp tổ chức theo trục kích thước — [research.md](research.md) R6).

Bốn file sửa ngoài package đều là sửa tối thiểu: `AttachmentEntity` gỡ hai trường, `MessageGcJob` đổi sang gọi collaborator mới, `AppProperties` thêm một record, `router.dart` thêm một route.

## Thứ tự triển khai đề xuất

Bám theo thứ tự ưu tiên user story của spec; mỗi lát cắt tự chạy được và tự kiểm được:

| Lát | Nội dung | Kết quả kiểm được |
|---|---|---|
| **0. Nền dữ liệu** | V52 + V53, entity, repository, backfill, `AppProperties` | Kho có sẵn nội dung → bảng mới có đủ dòng, mọi dòng `PERMANENT` |
| **1. Đo (P1)** | `MyDocumentsStorageService` + endpoint dung lượng + thanh dung lượng ở client | Con số hiển thị khớp tổng thật (SC-001) |
| **2. Dọn (P2)** | `MyDocumentsCleanupService` + 2 endpoint + màn dọn dẹp + `AttachmentReferenceCleaner` | Xoá 10 mục một lượt, dung lượng giảm đúng (SC-003), tin ở DM còn nguyên (SC-006) |
| **3. Lưu tạm (P3)** | `MyDocumentsStorageClassifier` + endpoint giữ dài hạn + `MyDocumentsExpiryJob` + nhãn client | Kho đầy vẫn lưu được (SC-004), quá hạn thì bị dọn (SC-005) |

Lát 0 là điều kiện của cả ba lát sau. Lát 1 và 2 độc lập với lát 3: có thể dừng sau lát 2 mà vẫn có một sản phẩm hoàn chỉnh — người dùng đo được và dọn được, chỉ chưa có cơ chế lưu tạm.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| Tách `MessageGcJob.cleanupAttachmentOf` thành `AttachmentReferenceCleaner` dùng chung, thay vì viết đường xoá tệp riêng trong `mydocuments/` | Quy tắc "chỉ xoá object khi không còn tin nào tham chiếu" (gồm cả nhánh tin cũ chỉ có `attachment_url`) đúng là thứ FR-024 cần, và nó bảo vệ dữ liệu ngoài kho | Chép sang package mới sẽ có hai bản của một quy tắc an toàn dữ liệu; bản nào lệch thì hậu quả là mất tệp của người dùng ở hội thoại khác. Vi phạm Nguyên tắc IV nặng hơn nhiều so với một refactor giữ nguyên hành vi |
| Gỡ hai cột `storage_class` + `expires_at` khỏi `attachments` — tức đảo một quyết định của đợt 1 vừa xong | Chỗ đặt cũ va với 030 INV-06 (tệp dùng chung giữa kho và tin gốc): đánh nhãn hết hạn ở đó sẽ xoá mất tệp của tin ngoài kho | *Để hoang hai cột và thêm bảng mới*: hai nguồn sự thật cho một khái niệm, nguồn sai lại dễ nhìn thấy hơn — người sửa sau sẽ đọc nhầm. *Giữ nguyên chỗ cũ và chấp nhận rủi ro*: mất dữ liệu người dùng, không thương lượng được. Drop an toàn vì 030 INV-11 ghi rõ chưa có đường ghi nào sinh `TEMPORARY` |
