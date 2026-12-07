# Implementation Plan: Đổ chuông cuộc gọi khi app không mở (Android)

**Branch**: `018-call-background-ring` | **Date**: 2026-07-17 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/018-call-background-ring/spec.md`

## Summary

Giai đoạn 2 của tính năng gọi (017): làm cuộc gọi đổ chuông được trên Android khi app chạy nền
hoặc bị kill. Backend thêm một `PushNotificationHandler` mới tiêu thụ sự kiện `call.invite` /
`call.ring.stop` **đã có sẵn** trong Outbox và gửi FCM data message priority HIGH tới thiết bị
Android của người được mời (kèm push hủy chuông). Frontend thêm `flutter_callkit_incoming` hiển
thị UI cuộc gọi đến native từ FCM background handler với guard 2 lớp chống chuông ma (timestamp
+ `GET /api/calls/{id}`); bấm Nghe mở app và tái dùng nguyên luồng accept của 017, bấm Từ chối
gọi REST decline thẳng từ background isolate. Vòng đời cuộc gọi phía server không đổi.

## Technical Context

**Language/Version**: Java 17 (Spring Boot 3.3.5) backend; Dart 3.x / Flutter 3.11+ frontend

**Primary Dependencies**: Backend: firebase-admin (sẵn có), pattern `PushNotificationHandler` +
`OutboxService` (sẵn có). Frontend: `firebase_messaging` + `flutter_local_notifications` (sẵn có),
**`flutter_callkit_incoming` (mới)**, `flutter_secure_storage` + `package:http` (sẵn có, dùng từ
background isolate).

**Storage**: Không có bảng mới — tái dùng `device_tokens` (V29) và `calls`/`call_participants` (V43)

**Testing**: JUnit 5 + MockMvc + Testcontainers (`CallPushHandlerTest`, IT cho `GET /api/calls/{id}`);
`flutter test` + mocktail cho parse payload push & luồng accept-from-push

**Target Platform**: Android (thiết bị có Google Play Services); iOS/Web ngoài phạm vi (spec)

**Project Type**: Web app 3 thành phần (Flutter ⇄ Spring Boot ⇄ Centrifugo) + FCM

**Performance Goals**: Chuông đến thiết bị ≤ 5s từ lúc bấm gọi (SC-001); tắt chuông từ xa ≤ 3s (SC-002)

**Constraints**: Data-only FCM (app tự vẽ UI, tránh nhân đôi thông báo — tiền lệ message push);
không log token/nội dung nhạy cảm; push không mang gì ngoài callId/conversationId/loại/tên+avatar
người gọi (FR-008)

**Scale/Scope**: Chat cá nhân, số thiết bị Android/user nhỏ (0..n); không đổi schema, 1 endpoint mới

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Nguyên tắc | Đánh giá |
|-----------|----------|
| I. Code dễ đọc | PASS — handler/service/API mới đặt tên theo ý đồ (`CallPushHandler`, `CallPushApi`); không magic string (event type, data key thành constant) |
| II. Module theo nghiệp vụ | PASS — backend: `chat/call/CallPushHandler` nằm trong feature call, tái dùng `notification/PushNotificationService` qua interface `PushNotificationHandler` (không đụng package notification); frontend: logic mới trong `services/` + `features/call/`, widget không gọi http trực tiếp |
| III. Dễ mở rộng | PASS — kênh push là consumer mới của sự kiện outbox sẵn có (Open/Closed); timeout đọc từ `app.call.ring-timeout-seconds`, không hard-code |
| IV. Không over-engineer | PASS — không dùng Telecom ConnectionService; không thêm bảng/queue mới; guard chuông ma 2 lớp là mức tối thiểu đạt SC-005 (research R3) |
| V. Bảo mật | PASS — payload push tối thiểu (FR-008), không log token FCM/JWT; `GET /api/calls/{id}` enforce membership (403); decline từ background dùng JWT trong secure storage |
| VI. Test ở biên | PASS — endpoint mới có IT happy + error path; handler có unit test; frontend test parse + luồng accept/decline-from-push bằng mocktail |
| VII. Vietnamese-first | PASS — spec/plan/tasks + `@DisplayName` tiếng Việt |

**Re-check sau Phase 1**: PASS — thiết kế không phát sinh vi phạm; `flutter_callkit_incoming` là
dependency frontend mới (ghi ADR ngắn vào `docs-app-chat/architecture.md` khi implement, tiền lệ
LiveKit 017).

## Project Structure

### Documentation (this feature)

```text
specs/018-call-background-ring/
├── plan.md              # File này
├── research.md          # Phase 0 — R1..R7
├── data-model.md        # Phase 1 — payload push + trạng thái liên quan
├── quickstart.md        # Phase 1 — test end-to-end trên máy Android thật
├── contracts/
│   └── call-push.md     # Contract FCM data message + GET /api/calls/{id}
└── tasks.md             # Phase 2 (/speckit-tasks)
```

### Source Code (repository root)

```text
chat-backend/src/main/java/com/example/chat/
├── chat/call/
│   ├── CallPushHandler.java          # MỚI — PushNotificationHandler cho call.invite/call.ring.stop
│   └── CallController.java           # SỬA — thêm GET /api/calls/{id}
└── (không đổi gì khác — CallLifecycleService/OutboxService giữ nguyên)

chat-backend/src/test/java/com/example/chat/chat/call/
├── CallPushHandlerTest.java          # MỚI — unit test map payload → data push
└── CallControllerIT.java             # SỬA — @Nested cho GET /api/calls/{id}

chat_frontend/
├── android/app/src/main/AndroidManifest.xml   # SỬA — USE_FULL_SCREEN_INTENT
├── lib/services/
│   ├── call_push_service.dart        # MỚI — nhận FCM call_*, guard chuông ma, show/end callkit,
│   │                                 #       decline REST từ background (CallPushApi)
│   └── push_notification_manager.dart # SỬA — route type=call_* trong background handler,
│                                      #       bỏ qua call_* ở onMessage (foreground)
├── lib/features/call/
│   └── call_controller.dart          # SỬA — acceptFromPush(callId): activeCalls() + event stream
│                                      #       → luồng accept 017; endCallkitIfShowing(callId)
├── lib/features/chat/
│   └── global_chat_listener.dart     # SỬA — CallInviteEvent/RingStop → đóng callkit native (R5)
└── test/services/call_push_service_test.dart   # MỚI
```

**Structure Decision**: Giữ nguyên kiến trúc 3 thành phần + package theo feature. Backend chỉ
thêm 1 handler trong `chat/call/` và 1 endpoint trên controller sẵn có. Frontend gói phần nhận
push cuộc gọi vào `services/call_push_service.dart` (IO wrapper, không import widget), phần
điều phối join vào `features/call/call_controller.dart` hiện hữu.

## Complexity Tracking

Không có vi phạm Constitution Check — bảng này để trống.
