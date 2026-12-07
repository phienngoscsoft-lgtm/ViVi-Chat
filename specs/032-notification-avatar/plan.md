# Implementation Plan: Ảnh đại diện trên thông báo tin nhắn

**Branch**: `032-notification-avatar` | **Date**: 2026-08-05 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/032-notification-avatar/spec.md`

**Note**: This template is filled in by the `/speckit-plan` command. See `.specify/templates/plan-template.md` for the execution workflow.

## Summary

Đính kèm ảnh đại diện của người gửi vào thông báo tin nhắn (push + local notification) trên Android, iOS, macOS, Windows, giống Zalo/Viber. Backend thêm URL avatar (bản 64px có sẵn) vào payload push; mỗi nền tảng tự tải ảnh về một file cục bộ rồi gắn vào API notification tương ứng của nền tảng đó, với timeout ngắn và fallback về ảnh mặc định khi lỗi — không được làm trễ/mất thông báo. iOS cần thêm một Notification Service Extension mới vì đây là cách duy nhất Apple cho phép sửa nội dung thông báo (đính ảnh) trước khi hiển thị.

## Technical Context

**Language/Version**: Java 17 (backend, `chat-backend/`), Dart 3.x / Flutter 3.11+ (frontend, `chat_frontend/`), Swift 5.9 (iOS Notification Service Extension — target mới, không phải Flutter/Dart)

**Primary Dependencies**:
- Backend: `firebase-admin` (đã dùng để gửi FCM/APNs qua `PushNotificationService`), `AvatarDto`/`AvatarProperties` (module `avatar/` đã có, tái dùng nguyên trạng).
- Frontend: `flutter_local_notifications 22.0.0` (đã pin — xác nhận có `ByteArrayAndroidBitmap`/`FilePathAndroidBitmap` cho Android `largeIcon`, `DarwinNotificationAttachment` cho macOS, `WindowsImage(Uri.file(...))` cho Windows `WindowsNotificationDetails.images`), `cached_network_image`/`flutter_cache_manager` (đã có trong pubspec, dùng `DefaultCacheManager().getSingleFile()` để tải+cache ảnh thành file cục bộ), `firebase_messaging` (đã có, Android background isolate).
- iOS: `UserNotifications` framework (native, không qua Dart) cho Notification Service Extension.

**Storage**: N/A — không thêm bảng DB. Ảnh avatar đã lưu sẵn trên MinIO qua module `avatar/` hiện có, phục vụ qua `AvatarProperties.publicBaseUrl()` (bucket **public-read**, không cần token/JWT để tải — xác nhận tại [AvatarProperties.java:14](../../chat-backend/src/main/java/com/example/chat/avatar/AvatarProperties.java)). Điều này loại bỏ nhu cầu chia sẻ JWT/App Group giữa app chính và iOS Notification Service Extension.

**Testing**: Backend: JUnit 5 + MockMvc/AssertJ, unit test cho `MessagePushHandler` (avatarUrl trong data payload — DM/room, có/không avatar) và `PushNotificationService` (mutable-content bật đúng lúc). Frontend: `flutter test` cho logic tải-cache-fallback trong `NotificationService` — thay nguồn tải bằng seam thủ công `avatarCacheFetcher` (top-level function var, `@visibleForTesting`) thay vì mock qua `mocktail`, vì đây là một hàm top-level chứ không phải object có thể mock được; ngưỡng timeout kiểm bằng `fake_async` để không phải đợi thời gian thật. iOS Notification Service Extension: kiểm thủ công (native XCTest ít tiền lệ trong repo, không bắt buộc theo constitution).

**Target Platform**: Android, iOS 15+, macOS, Windows (4 nền tảng đã có sẵn trong `chat_frontend/{android,ios,macos,windows}/`)

**Project Type**: Mobile + Desktop app (Flutter multi-platform) + Web service backend (Spring Boot) — mở rộng Option "Mobile + API" của template với 2 target desktop và 1 target native mới (iOS extension).

**Performance Goals**: Việc thêm avatar không được làm tăng thời gian từ lúc tin nhắn gửi tới lúc thông báo hiển thị quá 3 giây so với hiện tại (SC-003).

**Constraints**:
- Dùng bản ảnh **64px (`smallUrl`)** đã có sẵn từ `AvatarDto` — không cần thêm xử lý resize ở backend (đáp ứng FR-008 "bản thu nhỏ").
- Ngưỡng timeout tải ảnh PHẢI là cấu hình (`AppProperties`/hằng số có tên), không hard-code rải rác — áp dụng Nguyên tắc III của constitution.
- Không được chặn luồng gửi push hiện có (đồng bộ/bất đồng bộ) — chỉ thêm field vào payload sẵn có, không đổi hành vi gửi.

**Scale/Scope**: Áp dụng cho mọi push loại `message` (DM + room, cả hai chiều gửi/nhận), không đổi lược đồ dữ liệu, không thêm entity DB mới.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Nguyên tắc | Đánh giá |
|---|---|
| I. Code rõ ràng | Áp dụng ở bước implement (naming, hàm ngắn); không có rủi ro kiến trúc. |
| II. Package theo nghiệp vụ | Backend: thay đổi nằm trong `chat/message/` (MessagePushHandler) và `notification/` (PushNotificationService) — đúng package hiện có, không tạo layer mới. Frontend: thay đổi nằm trong `services/` (NotificationService — đã đúng vai trò "wrapper cho IO", không import widget) và `features/chat/` (global_chat_listener truyền avatar có sẵn) — không tạo `utils.dart` chung. |
| III. Boundary ở interface, cấu hình qua yml | Ngưỡng timeout tải ảnh đưa vào cấu hình (không hard-code). Backend không tạo interface mới vì tái dùng nguyên trạng `AvatarProperties`/`AvatarDto`. |
| IV. Không over-engineer | iOS Notification Service Extension là yêu cầu kỹ thuật bắt buộc của Apple (không phải abstraction thừa). Không thêm bảng DB, không thêm entity mới cho tính năng thuần hiển thị này. |
| V. Bảo mật | Avatar dùng URL public sẵn có (không phải dữ liệu nhạy cảm mới). Giữ nguyên nguyên tắc không log nội dung tin nhắn/PII — chỉ log metadata (có/không avatarUrl), không log URL kèm nội dung. |
| VI. Test ở biên | `MessagePushHandler` và `PushNotificationService` đã có test hiện hữu (`MessagePushHandlerTest`, `PushNotificationServiceTest` — cần xác nhận ở bước tasks) — bổ sung case avatarUrl. Không có endpoint HTTP mới nên không bắt buộc integration test mới, nhưng có unit test ở biên payload/push. |
| VII. Vietnamese-first | Test `@DisplayName`, tài liệu, spec đều tiếng Việt (đã áp dụng từ spec/plan này). |

**Kết quả**: PASS — không có vi phạm cần ghi vào Complexity Tracking.

## Project Structure

### Documentation (this feature)

```text
specs/032-notification-avatar/
├── plan.md              # This file (/speckit-plan command output)
├── research.md          # Phase 0 output (/speckit-plan command)
├── data-model.md        # Phase 1 output (/speckit-plan command)
├── quickstart.md        # Phase 1 output (/speckit-plan command)
└── tasks.md             # Phase 2 output (/speckit-tasks command - NOT created by /speckit-plan)
```

Không có `contracts/` — feature này không thêm REST endpoint mới, chỉ mở rộng payload push nội bộ (backend ⇄ 4 client); hợp đồng đó đã mô tả đủ trong `data-model.md` mục 1-3.

### Source Code (repository root)

```text
chat-backend/src/main/java/com/example/chat/
├── chat/message/
│   └── MessagePushHandler.java          # SỬA: thêm avatarUrl (smallUrl người gửi) vào data payload
├── notification/
│   └── PushNotificationService.java     # SỬA: bật Aps mutable-content khi data có avatarUrl (iOS)
├── avatar/
│   ├── AvatarDto.java                   # TÁI DÙNG nguyên trạng — không sửa
│   └── AvatarProperties.java            # TÁI DÙNG nguyên trạng — không sửa
└── user/
    └── UserRepository.java              # TÁI DÙNG — MessagePushHandler đã inject sẵn

chat_frontend/lib/
├── services/
│   ├── notification_service_io.dart     # SỬA: thêm tham số avatar, tải+cache qua DefaultCacheManager,
│   │                                     #      gắn AndroidNotificationDetails.largeIcon /
│   │                                     #      DarwinNotificationDetails.attachments /
│   │                                     #      WindowsNotificationDetails.images, timeout + fallback
│   └── push_notification_manager.dart   # SỬA: đọc avatarUrl từ FCM data (Android), truyền xuống
│                                         #      NotificationService khi tự vẽ local notification
└── features/chat/
    └── global_chat_listener.dart        # SỬA: nhánh app KHÔNG focus — DM giữ conv?.avatar (đúng sẵn);
                                          #      ROOM đổi sang avatar người gửi cụ thể qua senderProfilesProvider
                                          #      (conv?.avatar ở đây là avatar NHÓM — sai theo FR-003, phát
                                          #      hiện lúc implement, không phải chỉ "truyền cái sẵn có")

chat_frontend/ios/
├── Runner/                              # kiểm tra entitlements (network client — đã có sẵn)
└── NotificationServiceExtension/        # MỚI — target Xcode + Swift
    ├── NotificationService.swift        # tải avatarUrl từ userInfo, tạo UNNotificationAttachment
    └── Info.plist                       # khai NSExtension cho UNNotificationServiceExtension
```

**Structure Decision**: Thay đổi trải trên 3 vùng độc lập, mỗi vùng theo đúng package/layer hiện có của repo (không tạo cấu trúc mới):
1. Backend — 2 file trong package nghiệp vụ đã có (`chat/message/`, `notification/`), tái dùng module `avatar/` sẵn có.
2. Frontend Dart (Android/macOS/Windows) — sửa trong `services/` (IO wrapper) và `features/chat/` (nơi đã gọi `showLocalNotification`), không cần file mới.
3. iOS native — 1 target Xcode hoàn toàn mới (`NotificationServiceExtension`), độc lập với Dart, chỉ giao tiếp qua payload APNs.

## Complexity Tracking

*Không có vi phạm Constitution Check cần biện minh — bảng này để trống.*
