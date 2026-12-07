# Tasks: Đổ chuông cuộc gọi khi app không mở (Android)

**Input**: Design documents from `/specs/018-call-background-ring/`
**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/call-push.md, quickstart.md

**Tests**: Constitution VI (NON-NEGOTIABLE) — endpoint mới phải có IT happy + error path; handler
backend có unit test; logic push frontend có test mocktail. Test tự động cho hành vi native
(chuông, full-screen) thay bằng smoke test thủ công theo quickstart.

**Organization**: Task nhóm theo user story của spec để mỗi story test độc lập được.

## Phase 1: Setup

- [x] T001 [P] Thêm `flutter_callkit_incoming` vào `chat_frontend/pubspec.yaml`, chạy `flutter pub get`; xác nhận build Android không vỡ (`flutter build apk --debug` hoặc `flutter analyze`)
- [x] T002 [P] Thêm quyền `android.permission.USE_FULL_SCREEN_INTENT` vào `chat_frontend/android/app/src/main/AndroidManifest.xml` (research R6; POST_NOTIFICATIONS đã có từ hạ tầng notification)

## Phase 2: Foundational (chặn mọi user story)

- [x] T003 Endpoint `GET /api/calls/{id}` trong `chat-backend/.../chat/call/CallController.java` + method đọc trạng thái trong `CallLifecycleService` (hoặc query trực tiếp repo): trả `CallResponse` cả khi ended, enforce membership 403, không tồn tại 404 — theo contracts/call-push.md mục 4 (guard chuông ma R3/R7)
- [x] T004 [P] IT bổ sung `@Nested GET /api/calls/{id}` trong `chat-backend/.../chat/call/CallControllerIT.java`: member + ringing → 200 status=ringing; call ended → 200 status=ended + outcome; không phải member → 403 (FR-017/017); id không tồn tại → 404 (`@DisplayName` tiếng Việt, trace FR-003)
- [x] T005 [P] `chat_frontend/lib/services/call_push_api.dart`: client REST tối giản dùng được từ background isolate (KHÔNG qua ProviderScope) — đọc JWT từ `flutter_secure_storage` (khuôn `services/auth_storage.dart`), `getCallStatus(callId)` → GET /api/calls/{id}, `decline(callId)` → POST /api/calls/{id}/decline; base URL từ `core/env.dart` (research R4)

**Checkpoint**: backend trả được trạng thái call theo id; client có đường REST độc lập app.

## Phase 3: User Story 1 — Nhận cuộc gọi khi app không mở (P1) 🎯 MVP

**Goal**: App kill/background trên Android → đổ chuông UI native, Nghe vào được đàm thoại, Từ chối báo được người gọi.

**Independent Test**: quickstart.md kịch bản 1, 2, 3, 9 trên máy Android thật.

- [x] T006 [US1] `chat-backend/.../chat/call/CallPushHandler.java` implements `PushNotificationHandler`: `supports("call.invite")`, trích userId từ kênh `system:{userId}`, build data map `type=call_invite, callId, conversationId, isRoom, mediaType, callerName, callerAvatarUrl?, at` (constants, contract mục 1) → `pushNotificationService.sendPushNotification(userId, null, null, data)` (data-only; khuôn `MessagePushHandler`)
- [x] T007 [P] [US1] Unit test `chat-backend/.../chat/call/CallPushHandlerTest.java`: payload `call.invite` → đúng data map (đủ key, không thừa nội dung nhạy cảm — FR-008); `supports` từ chối eventType khác; kênh không phải `system:` → bỏ qua (`@DisplayName` tiếng Việt, AAA)
- [x] T008 [US1] `chat_frontend/lib/services/call_push_service.dart`: xử lý `call_invite` từ background isolate — guard 2 lớp (bỏ qua nếu `now - at > 60s`; gọi `CallPushApi.getCallStatus` timeout ~2s, chỉ show khi `ringing` hoặc API lỗi — R3) → `FlutterCallkitIncoming.showCallkitIncoming` (id=callId, tên+avatar người gọi, nhãn thoại/video, duration 60_000, ringtone `system_ringtone_default` — R6, FR-002/FR-003)
- [x] T009 [US1] Route push trong `chat_frontend/lib/services/push_notification_manager.dart`: background handler nhánh `type=call_invite|call_cancel` → `CallPushService` (TRƯỚC nhánh vẽ local notification); `FirebaseMessaging.onMessage` (foreground) bỏ qua `call_*` (FR-007, R5)
- [x] T010 [US1] Luồng Nghe trong `chat_frontend/lib/features/call/call_controller.dart` + wiring khởi động app (`app.dart`/nơi init push): lắng `FlutterCallkitIncoming.onEvent` `ACTION_CALL_ACCEPT` + quét `activeCalls()` khi app mở lạnh → `acceptFromPush(callId)`: xin quyền micro/camera (FR-019/017) → `POST accept` → connect LiveKit → push `/call/:id`; call đã kết thúc (410) → `AppToast` "Cuộc gọi đã kết thúc" (edge case spec)
- [x] T011 [US1] Luồng Từ chối/timeout trong `chat_frontend/lib/services/call_push_service.dart`: `ACTION_CALL_DECLINE` → `CallPushApi.decline(callId)` (lỗi mạng → vẫn đóng UI local, server tự timeout); `ACTION_CALL_TIMEOUT` → chỉ log (server tự chốt missed — contract mục 3)
- [x] T012 [P] [US1] Test `chat_frontend/test/services/call_push_service_test.dart` (mocktail, mock CallPushApi + wrapper callkit): push `at` quá 60s → không show; status=ended → không show; status=ringing → show đúng callId/tên; API lỗi → vẫn show; decline gọi đúng endpoint
- [ ] T013 [US1] Smoke thủ công quickstart kịch bản 1, 2, 3, 9 trên máy Android thật (SC-001, SC-003)

**Checkpoint**: US1 chạy độc lập — gọi được người có app kill. MVP sẵn sàng.

## Phase 4: User Story 2 — Chuông dừng đúng lúc, không chuông ma (P2)

**Goal**: Hủy/timeout/trả lời nơi khác → UI native đóng ≤ 3s trên mọi thiết bị.

**Independent Test**: quickstart.md kịch bản 4, 5, 7, 8.

- [x] T014 [US2] Mở rộng `chat-backend/.../chat/call/CallPushHandler.java`: `supports("call.ring.stop")` → data map `type=call_cancel, callId, reason` (contract mục 2, FR-006)
- [x] T015 [P] [US2] Unit test bổ sung trong `CallPushHandlerTest.java`: payload `call.ring.stop` → đúng data map; đủ tập reason `timeout/cancelled/ended/accepted_elsewhere/declined_elsewhere`
- [x] T016 [US2] Xử lý `call_cancel` trong `chat_frontend/lib/services/call_push_service.dart`: `FlutterCallkitIncoming.endCall(callId)` (idempotent — không có UI đang hiển thị thì no-op)
- [x] T017 [P] [US2] Test bổ sung trong `call_push_service_test.dart`: `call_cancel` → endCall đúng callId; cancel tới trước invite (out-of-order) → invite sau đó bị guard status chặn
- [ ] T018 [US2] Smoke thủ công quickstart kịch bản 4, 5, 7, 8 (SC-002, SC-005)

**Checkpoint**: chuông ma = 0 trong smoke test.

## Phase 5: User Story 3 — Không chuông đôi khi app foreground (P3)

**Goal**: App mở → chỉ overlay 017 + 1 nguồn chuông; UI native không chồng.

**Independent Test**: quickstart.md kịch bản 6.

- [x] T019 [US3] Defensive dedupe trong `chat_frontend/lib/features/chat/global_chat_listener.dart`: khi nhận `CallInviteEvent`/`CallRingStopEvent` qua Centrifugo → `FlutterCallkitIncoming.endCall(callId)` đóng UI native nếu background handler vừa hiển thị trong cửa sổ giao thoa (R5, FR-007); gọi qua `CallPushService` để widget không import package callkit trực tiếp
- [x] T020 [P] [US3] Test bổ sung trong `call_push_service_test.dart` (hoặc test global_chat_listener hiện có): foreground nhận `call_invite` qua FCM → KHÔNG show callkit; CallInviteEvent tới khi callkit đang hiển thị → endCall được gọi đúng callId
- [ ] T021 [US3] Smoke thủ công quickstart kịch bản 6 (SC-004)

**Checkpoint**: cả 3 story độc lập xong.

## Phase 6: Polish & Cross-Cutting

- [x] T022 [P] Cập nhật `docs-app-chat/api.md` (endpoint `GET /api/calls/{id}` + mục "Push cuộc gọi"), `docs-app-chat/architecture.md` (ADR ngắn: flutter_callkit_incoming + kênh FCM cho call — tiền lệ ADR LiveKit), `docs-app-chat/roadmap.md` (giai đoạn 2 Android xong; iOS CallKit/PushKit chờ tài khoản Apple Developer)
- [x] T023 `dart format .` + `flutter analyze` sạch (chat_frontend); `mvn verify` xanh (chat-backend)
- [x] T024 Rà bảo mật đối chiếu Constitution V: payload push không chứa nội dung ngoài contract (FR-008), không log JWT/token FCM trong `CallPushApi`/`CallPushService`, `GET /api/calls/{id}` từ chối non-member (403)
- [ ] T025 Smoke test thủ công đầy đủ 10 kịch bản quickstart.md trên máy Android thật (bao gồm kịch bản 10 — thu hồi full-screen intent), ghi kết quả vào PR description

## Dependencies

```
Phase 1 (T001-T002) ──┐
Phase 2 (T003-T005) ──┴──▶ US1 (T006-T013) ──▶ US2 (T014-T018) ──▶ US3 (T019-T021) ──▶ Polish (T022-T025)
```

- T003 chặn T004, T008 (guard cần endpoint); T005 chặn T008, T011.
- US2 phụ thuộc US1 tối thiểu ở T009 (route `call_cancel` đã sẵn) và T008 (service tồn tại) —
  phần backend T014 chỉ phụ thuộc T006 (cùng file handler).
- US3 độc lập backend, phụ thuộc T008/T009 phía client.

## Parallel Execution Examples

- Phase 1+2: T001, T002, T005 song song; T004 song song với T005 sau khi T003 xong.
- US1: T007 (BE test) song song với T008-T011 (FE); T012 song song với T013.
- US2: T015 ‖ T016-T017.
- Polish: T022 ‖ T023.

## Implementation Strategy

MVP = Phase 1 + 2 + US1 (T001-T013): người dùng thật nhận được cuộc gọi khi app kill — giá trị
cốt lõi. US2 bắt buộc trước khi phát hành rộng (chuông ma). US3 nhỏ, chốt trải nghiệm foreground.
Backend cực mỏng (1 handler + 1 endpoint) nên ưu tiên hoàn thiện và test kỹ phía Android client.
