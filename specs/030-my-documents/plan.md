# Implementation Plan: My Documents — kho lưu trữ cá nhân

**Branch**: `030-my-documents` | **Date**: 2026-08-02 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/030-my-documents/spec.md`

## Summary

Tạo cho mỗi người dùng đúng một hội thoại đặc biệt `type = "self"` đóng vai kho cá nhân, rồi chồng lên đó ba năng lực: gửi trực tiếp, lưu một chạm từ hội thoại khác (sao chép), và duyệt theo tab loại nội dung.

Cách tiếp cận xuyên suốt: **không dựng module quản lý tệp mới**. Hội thoại self đi qua đúng pipeline đã có — `MessageService.persist` cho việc gửi, lõi sao chép của `ForwardService` cho việc lưu, `ConversationMediaController` cho các tab. Phần phải viết mới chỉ là ba mảnh mỏng: một service cấp phát kho, một authz guard riêng, và một kênh realtime riêng.

Đợt 1 dựng thêm tầng dữ liệu cho hạn mức (`storage_class` + `expires_at` trên attachment) nhưng chưa dùng: mỗi tệp vào kho phải được phân loại **ngay tại thời điểm lưu**, thêm cột sau sẽ không backfill được.

## Technical Context

**Language/Version**: Java 17 (backend) · Dart 3.x / Flutter 3.x (frontend)

**Primary Dependencies**: Spring Boot 3.3.5, Flyway, PostgreSQL 15/16, Centrifugo v6, MinIO; Riverpod, go_router, `package:http`, `centrifuge`

**Storage**: PostgreSQL (hội thoại, tin nhắn, attachment metadata) · MinIO (tệp)

**Testing**: JUnit 5 + MockMvc + AssertJ + Testcontainers Postgres (backend) · `flutter test` + mocktail (frontend)

**Target Platform**: Web, macOS/Windows desktop, iOS/Android

**Project Type**: Ứng dụng 3 thành phần — `chat_frontend ⇄ chat-backend (:8080) ⇄ centrifugo (:8000)`

**Performance Goals**: Nội dung đồng bộ giữa các thiết bị ≤ 3s (SC-002); tab lọc tải trang đầu ≤ 1s với kho ~200 mục

**Constraints**: Không nhân bản tệp trên MinIO khi lưu (FR-010); không phát sinh push cho nội dung tự gửi (FR-007); kho luôn `unread = 0` (FR-006)

**Scale/Scope**: Quy mô cá nhân — hàng trăm tới hàng nghìn mục mỗi kho

## Constitution Check

*GATE: Phải qua trước Phase 0. Kiểm lại sau Phase 1.*

| Nguyên tắc | Đánh giá | Ghi chú |
|---|---|---|
| I. Code dễ đọc | ✅ | Đặt tên theo nghiệp vụ: `MyDocumentsProvisioningService`, `MyDocumentsAccessGuard`. Hằng `ConversationEntity.TYPE_SELF` thay vì chuỗi rời rạc. |
| II. Module theo nghiệp vụ | ✅ | Package mới `chat/mydocuments/` tự chứa controller/service/dto. Không sửa `chat/dm/` ngoài việc thêm hằng kênh. |
| III. Dễ mở rộng | ✅ | Cấp phát kho idempotent qua ràng buộc `dm_key UNIQUE` sẵn có. Ngưỡng dung lượng vào `AppProperties`, không hard-code. |
| IV. Không over-engineer | ⚠️ | Xem Complexity Tracking: một refactor nhỏ ở `ForwardService` để không nhân bản logic sao chép. |
| V. Bảo mật | ✅ | Kho chỉ chủ sở hữu truy cập; guard kiểm quyền ở mọi endpoint. Không thêm secret. |
| VI. Test ở biên | ✅ | Mỗi endpoint mới có IT (happy + error). `@DisplayName` tiếng Việt, trace `// FR-xxx`. |
| VII. Vietnamese-first | ✅ | Spec/plan/test tiếng Việt. Riêng nhãn hiển thị "My Documents" giữ tiếng Anh theo FR-003 và Assumptions. |

**Kết luận**: qua gate, một mục cần ghi nhận ở Complexity Tracking.

## Project Structure

### Documentation (this feature)

```text
specs/030-my-documents/
├── plan.md              # File này
├── research.md          # Phase 0 — 6 quyết định kỹ thuật
├── data-model.md        # Phase 1 — thay đổi schema + bất biến
├── quickstart.md        # Phase 1 — cách chạy & kiểm thử tay
├── contracts/
│   └── my-documents-api.yaml
├── checklists/
│   └── requirements.md
└── tasks.md             # Phase 2 — do /speckit-tasks sinh
```

### Source Code (repository root)

```text
chat-backend/src/main/java/com/example/chat/
├── chat/
│   ├── mydocuments/                      # MỚI — package của feature
│   │   ├── MyDocumentsController.java        # GET kho, POST lưu
│   │   ├── MyDocumentsMessageController.java # POST/GET tin nhắn trong kho
│   │   ├── MyDocumentsProvisioningService.java
│   │   ├── MyDocumentsMessageService.java
│   │   ├── MyDocumentsAccessGuard.java
│   │   └── MyDocumentsDtos.java
│   ├── conversation/
│   │   ├── ConversationEntity.java       # SỬA — thêm TYPE_SELF + isSelf()
│   │   ├── ConversationsService.java     # SỬA — toSelfSummary(), unread = 0
│   │   └── media/                        # SỬA — thêm endpoint texts
│   ├── forward/ForwardService.java       # SỬA — tách lõi sao chép dùng chung
│   ├── dm/ChannelNames.java              # SỬA — thêm self(userId)
│   └── attachment/
│       ├── AttachmentEntity.java         # SỬA — storageClass + expiresAt
│       └── AttachmentGcJob.java          # SỬA — không xoá tệp còn tham chiếu
├── notification/PushNotificationService.java  # SỬA — bỏ qua hội thoại self
└── resources/db/migration/
    └── V50__attachment_storage_class.sql # MỚI

chat_frontend/lib/
├── data/
│   ├── my_documents_repository.dart      # MỚI
│   └── models/conversation_summary.dart  # SỬA — isSelf
└── features/chat/
    ├── my_documents/                     # MỚI
    │   ├── my_documents_intro_card.dart      # thẻ giới thiệu + nút ghim (mobile)
    │   └── my_documents_tab_bar.dart         # All · Photos · Files · Links · Texts
    ├── info/storage_screen.dart          # SỬA — thêm tab all + texts
    ├── widgets/nav_rail.dart             # SỬA — icon kho (desktop)
    └── widgets/message_action_overlay*   # SỬA — mục "Lưu vào My Documents"

centrifugo/config.json                    # SỬA — namespace kênh self
```

**Structure Decision**: Backend đặt toàn bộ phần mới vào package nghiệp vụ `chat/mydocuments/` theo Nguyên tắc II; các file ngoài package chỉ nhận sửa đổi tối thiểu và có thể liệt kê hết trong một màn hình. Frontend gom UI riêng của kho vào `features/chat/my_documents/`, còn phần duyệt theo loại thì mở rộng `storage_screen` đang có thay vì viết màn mới — tránh hai bản sao của cùng một lưới nội dung.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| Sửa `ForwardService` để tách lõi sao chép thành method dùng chung, thay vì viết logic sao chép riêng trong `mydocuments/` | `ForwardService.forward` chặn tường minh `SELF_FORWARD_NOT_ALLOWED` nên không gọi thẳng được; nhưng phần lõi (nạp tin, chặn tin đã thu hồi, chặn nhắc hẹn, tạo bản sao giữ `forwarded_from`, idempotency theo `clientBatchId`) là đúng thứ My Documents cần | Viết bản sao logic trong package mới sẽ nhân đôi 5 quy tắc nghiệp vụ ở hai nơi — vi phạm Nguyên tắc IV nặng hơn nhiều so với một refactor giữ nguyên hành vi hiện tại. Thêm cờ `saveToSelf` vào `ForwardRequest` cũng bị loại: làm bẩn contract công khai của forward để phục vụ một luồng khác. |
