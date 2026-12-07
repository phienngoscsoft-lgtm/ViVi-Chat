# Implementation Plan: Secure Attachment Access — Khoá quyền truy cập file đính kèm & dọn file mồ côi

**Branch**: `016-secure-attachment-access` | **Date**: 2026-07-11 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/016-secure-attachment-access/spec.md`

## Summary

Khoá truy cập ẩn danh vào bucket `chat-attachments`, chuyển mọi lượt tải sang **presigned GET URL TTL ngắn** (mặc định 15 phút) do backend cấp sau khi xác thực thành viên hội thoại. Link được **đính sẵn trong mọi response chứa tin nhắn** (chốt tại Clarifications) qua choke point `MessagePayload.of()`; thêm endpoint refresh link lẻ. Upload qua presign được **kiểm chứng nội dung thật** (HEAD size + magic-byte Tika trên N byte đầu) trước khi gắn vào tin nhắn. Vòng đời attachment quản lý bằng **bảng `attachments`** (PENDING → ATTACHED → DELETED) + job GC dọn object mồ côi sau 24h; dữ liệu cũ **backfill một lần** bằng Flyway migration.

## Technical Context

**Language/Version**: Java 17 (Spring Boot 3.3.5) + Dart 3.x (Flutter 3.11+)

**Primary Dependencies**: spring-boot-starter-{web,validation,data-jpa}, AWS SDK S3 (đã dùng cho MinIO, gồm `S3Presigner`), Apache Tika (đã dùng), Flyway; FE: flutter_riverpod, cached_network_image, http

**Storage**: PostgreSQL 15/16 (bảng mới `attachments`, migration V40+V41) + MinIO S3-compatible (bucket `chat-attachments` — tắt anonymous download)

**Testing**: JUnit 5 + MockMvc + AssertJ + Testcontainers Postgres (backend); flutter test + mocktail (frontend)

**Target Platform**: Backend Linux/macOS self-host :8080; Frontend Flutter web/mobile

**Project Type**: Web application (backend Spring Boot + frontend Flutter, package theo feature)

**Performance Goals**: Ảnh trong lịch sử hiển thị ≤2s (SC-003); ký presigned URL là phép tính HMAC cục bộ (~µs/URL, không gọi mạng) nên đính URL vào history 50 tin không tăng độ trễ đáng kể

**Constraints**: Không thêm round-trip cho render lần đầu (FR-016); cache ảnh FE phải ổn định dù URL đổi chữ ký mỗi lần cấp (cacheKey = attachmentId); không log presigned URL đầy đủ (chứa chữ ký)

**Scale/Scope**: Hàng chục nghìn tin nhắn hiện hữu cần backfill; ~6 endpoint chạm tới; 2 luồng upload; 1 job GC mới

## Constitution Check

*Constitution repo còn là template — dùng "Nguyên tắc cốt lõi" trong `CLAUDE.md` làm gate:*

| Gate | Đánh giá |
|------|----------|
| Package theo feature, tách Controller/Service/Repository/DTO | ✅ Mọi code mới nằm trong `chat/attachment/` (mở rộng package sẵn có); entity/DTO tách lớp |
| Boundary ở interface | ✅ Tái dùng `StorageClient` (đã là interface; thêm presignGet/headObject/readFirstBytes) |
| Cấu hình qua `AppProperties`, không magic number | ✅ TTL link, orphan-hours, cron → `application.yml` + record trong `AppProperties` |
| Không over-engineer | ✅ Không thêm bảng "download_grants" (grant = presigned URL stateless); không refcount — đếm tham chiếu bằng query khi GC |
| Test ở biên | ✅ IT cho access control + verify presign + refresh; unit cho signer/GC |
| Bảo mật: không log secret/PII | ✅ Log từ chối cấp quyền chỉ ghi userId + attachmentId, không ghi URL đã ký |

**Kết luận**: PASS — không có vi phạm cần justify. (Re-check sau Phase 1: vẫn PASS, Complexity Tracking trống.)

## Project Structure

### Documentation (this feature)

```text
specs/016-secure-attachment-access/
├── plan.md              # File này
├── research.md          # Phase 0
├── data-model.md        # Phase 1
├── quickstart.md        # Phase 1
├── contracts/
│   └── attachment-api.yaml
└── tasks.md             # (/speckit-tasks tạo sau)
```

### Source Code (repository root)

```text
chat-backend/src/main/java/com/example/chat/
├── chat/attachment/                    # feature package sẵn có — mở rộng
│   ├── AttachmentController.java       # sửa: upload/presign trả attachmentId; thêm GET /{id}/url
│   ├── AttachmentService.java          # sửa: ghi bảng attachments; thêm verifyAndAttach(), refreshUrl()
│   ├── AttachmentEntity.java           # MỚI: JPA entity bảng attachments
│   ├── AttachmentRepository.java       # MỚI: Spring Data JPA
│   ├── AttachmentUrlSigner.java        # MỚI: bọc S3Presigner GET, TTL từ config
│   ├── AttachmentGcJob.java            # MỚI: dọn PENDING quá orphan-hours
│   ├── AttachmentDtos.java             # sửa: thêm attachmentId, expiresAt, refresh response
│   ├── StorageClient.java              # sửa interface: presignGet, headObject, readFirstBytes
│   └── MinioStorageClient.java         # sửa impl tương ứng
├── chat/dm/DmDtos.java                 # sửa MessagePayload.of(): attachment kèm id + url đã ký
├── chat/dm/DmService.java              # sửa: nhận attachmentId, gọi verifyAndAttach()
├── chat/room/RoomMessageService.java   # sửa: như DmService
├── chat/message/MessageEntity.java     # sửa: thêm cột attachment_id (FK)
├── chat/message/MessageGcJob.java      # sửa: chỉ xoá object khi không còn message sống tham chiếu
└── config/AppProperties.java           # sửa: Storage thêm downloadUrlTtlMinutes; record Attachment(orphanHours, gcCron)

chat-backend/src/main/resources/db/migration/
├── V40__create_attachments.sql         # MỚI: bảng attachments + cột messages.attachment_id
└── V41__backfill_attachments.sql       # MỚI: backfill từ messages.attachment_url (một lần)

chat-backend/src/test/java/com/example/chat/chat/attachment/
├── AttachmentAccessControlIT.java      # MỚI: member/non-member/recalled/expired
├── AttachmentVerifyIT.java             # MỚI: fake mime, sai size, hợp lệ
└── AttachmentGcJobTest.java            # MỚI: orphan bị dọn, attached được giữ

chat_frontend/lib/
├── data/attachment_repository.dart     # sửa: refreshUrl(attachmentId)
├── data/models/attachment.dart         # sửa: thêm id + expiresAt
├── features/chat/widgets/message_bubble_image.dart   # sửa: cacheKey=id, auto-refresh khi lỗi/hết hạn
└── features/chat/widgets/message_bubble_file.dart    # sửa: xin link mới trước khi mở/tải

docker-compose.dev.yml                  # sửa: bỏ `mc anonymous set download` cho chat-attachments
```

**Structure Decision**: Web application 2 project sẵn có (`chat-backend` + `chat_frontend`); toàn bộ logic mới gói trong feature package `chat/attachment/` hiện hữu, chỉ sửa điểm chạm tối thiểu ở dm/room/message. Không tạo package mới, không util chung.

## Complexity Tracking

*(trống — Constitution Check PASS, không có vi phạm cần justify)*
