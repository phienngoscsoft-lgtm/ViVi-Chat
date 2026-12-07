# Tasks: Gọi thoại/video trong cuộc trò chuyện (giai đoạn 1 — foreground)

**Input**: Design documents from `/specs/017-livekit-call/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Theo Constitution VI — mọi endpoint `/api/calls/*` + webhook có integration test
(happy + error path); logic parse sự kiện và notifier phía Flutter có unit test.

**Organization**: Task nhóm theo user story. Thứ tự story: US1 (P1, MVP) → US4 (P2,
điều khiển — cần cho mọi cuộc gọi thực tế) → US2 (P2, video) → US3 (P3, nhóm).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: chạy song song được (khác file, không phụ thuộc task chưa xong)
- **[Story]**: US1..US4 theo spec.md

---

## Phase 1: Setup (hạ tầng LiveKit)

**Purpose**: LiveKit chạy được ở dev + prod, client có SDK — chưa có logic nghiệp vụ.

- [x] T001 [P] Tạo `livekit/config.yaml`: port 7880 (signal), `rtc.tcp_port: 7881`, `rtc.udp_port: 7882` (UDP mux), `rtc.use_external_ip: true`, `turn.udp_port: 3478`, `webhook.urls` → backend, key/secret đọc từ env (research R6)
- [x] T002 [P] Thêm service `livekit` vào `docker-compose.dev.yml` (image `livekit/livekit-server` v1.x pin minor, mount config read-only, ports 7880/7881/tcp + 7882/3478/udp, secret dev-local cố định theo tiền lệ Centrifugo dev)
- [x] T003 [P] Thêm service `livekit` vào `docker-compose.prod.yml` (env từ `.env`, chỉ publish 7881/7882/3478 ra host, 7880 chỉ cho nginx) + cập nhật `.env.example` với `LIVEKIT_API_KEY`, `LIVEKIT_API_SECRET`, `LIVEKIT_WS_URL`, `LIVEKIT_API_URL`
- [x] T004 [P] Thêm `location /livekit/` vào `nginx.conf` proxy_pass `http://livekit:7880/` (copy khuôn block `/connection/websocket` của Centrifugo, header Upgrade + timeout)
- [x] T005 [P] Thêm `livekit_client: ^2.8.0` và `permission_handler` vào `chat_frontend/pubspec.yaml`; khai quyền nền tảng: `NSMicrophoneUsageDescription`/`NSCameraUsageDescription` trong `chat_frontend/ios/Runner/Info.plist`, `RECORD_AUDIO`/`CAMERA`/foreground service type trong `chat_frontend/android/app/src/main/AndroidManifest.xml`
- [x] T006 Smoke: `make up` → `curl http://localhost:7880` trả 200; `flutter pub get` xanh

**Checkpoint**: hạ tầng sẵn sàng — chưa đụng code nghiệp vụ.

---

## Phase 2: Foundational (chặn mọi user story)

**Purpose**: schema, config, token service, DTO, kênh sự kiện — mọi story cần.

- [x] T007 Migration `chat-backend/src/main/resources/db/migration/V43__call.sql`: bảng `calls`, `call_participants`, partial unique index `uq_calls_live_per_conversation`, index `idx_call_participants_user_live` (data-model.md)
- [x] T008 [P] `chat-backend/.../livekit/LivekitProperties.java` (`@ConfigurationProperties(prefix="livekit")`: wsUrl, apiUrl, apiKey, apiSecret, tokenTtlSeconds) + block `livekit:` và `app.call:` (ringTimeoutSeconds=60, maxParticipants=8, reconnectGraceSeconds=30) trong `application.yml` + nested record `Call` trong `config/AppProperties.java`
- [x] T009 `chat-backend/.../livekit/LivekitTokenService.java`: ký access token JWT HS256 bằng jjwt — claim `iss`=apiKey, `sub`=identity, `video` grant `{roomJoin: true, room: "call-<id>"}`, exp theo tokenTtlSeconds (khuôn `CentrifugoJwtService`)
- [x] T010 [P] Unit test `chat-backend/.../livekit/LivekitTokenServiceTest.java`: decode token, verify claim/grant/exp (`@DisplayName` tiếng Việt, AAA)
- [x] T011 [P] `chat-backend/.../chat/call/CallEntity.java`, `CallParticipantEntity.java`, `CallRepository.java`, `CallParticipantRepository.java` (query busy-check theo data-model.md)
- [x] T012 [P] `chat-backend/.../chat/call/CallDtos.java` (CreateCallRequest, CallResponse, JoinInfo, CallRef) + hằng `CALL = "call"` trong `chat/message/MessageContentType.java` + field `callRef` trong `DmDtos.MessagePayload` (tiền lệ `poll`)
- [x] T013 [P] Frontend: `ChatEvent` subclasses mới (`CallInviteEvent`, `CallRingStopEvent`, `CallStatusEvent`) + case trong `_parseEvent` của `chat_frontend/lib/services/centrifugo_service.dart` theo contracts/realtime-events.md
- [x] T014 [P] Unit test `chat_frontend/test/services/call_events_parse_test.dart`: parse 3 loại sự kiện call.* từ JSON contract
- [x] T015 [P] `chat_frontend/lib/data/models/call.dart` (Call, CallJoinInfo, CallRef) + parse `callRef` trong `data/models/message.dart` + nhãn preview "[Cuộc gọi]" trong `contentTypeSnippet`
- [x] T016 [P] `chat_frontend/lib/data/call_repository.dart`: create/accept/decline/cancel/leave/getActive qua `apiClientProvider` (khuôn `poll_repository.dart`)
- [x] T017 `chat_frontend/lib/services/call_media_service.dart`: wrapper `livekit_client` — connect(url, token), publish mic, mute/unmute, enable/disable camera, switch camera, speakerphone, stream `connectionState`; widget không import livekit_client trực tiếp

**Checkpoint**: nền móng xong — các user story bắt đầu được.

---

## Phase 3: User Story 1 — Gọi thoại 1-1 (Priority: P1) 🎯 MVP

**Goal**: hai người trong DM gọi thoại được cho nhau khi app mở: đổ chuông (đa thiết
bị), nghe/từ chối/hủy/nhỡ/bận, kết thúc, tin nhắn hệ thống ghi lại.

**Independent Test**: quickstart.md bước 4.1–4.7 (2 trình duyệt/thiết bị).

### Backend

- [x] T018 [US1] `chat-backend/.../chat/call/CallLifecycleService.java`: createCall (verify membership qua `RoomAccessGuard`/dm suffix + busy FR-008 + call sống sẵn có), accept, decline, cancel, leave, endWithOutcome — state machine theo data-model.md, publish `call.invite`/`call.ring.stop`/`call.status` qua `OutboxService`/fire-and-forget (contracts/realtime-events.md)
- [x] T019 [US1] Chèn tin nhắn hệ thống khi call kết thúc trong `CallLifecycleService`: message `content_type=call` + metadata `call` + text fallback tiếng Việt, guard idempotent bằng `calls.message_id` (FR-007, khuôn `RoomMembershipService` system message)
- [x] T020 [US1] `chat-backend/.../chat/call/CallController.java`: POST `/api/calls`, `/{id}/accept`, `/{id}/decline`, `/{id}/cancel`, `/{id}/leave`, GET `/api/calls/active` — mã lỗi theo contracts/call-api.yaml (403/409/410/422)
- [x] T021 [US1] `chat-backend/.../livekit/LivekitWebhookController.java`: POST `/api/livekit/webhook`, verify JWT chữ ký LiveKit bằng apiKey/secret, xử lý `participant_joined` (→ ACTIVE, set joined_at), `participant_left`, `room_finished` — idempotent, gọi `CallLifecycleService`
- [x] T022 [US1] `chat-backend/.../chat/call/CallRingTimeoutJob.java`: `@Scheduled` quét call RINGING quá `app.call.ring-timeout-seconds` → ENDED(missed) + `call.ring.stop(timeout)` (FR-005)
- [x] T023 [US1] Integration test `chat-backend/.../chat/call/CallControllerIT.java`: `@Nested` theo nhánh — tạo call happy (200 + JoinInfo + invite trong outbox), không phải member → 403 (FR-017), caller bận → 409 (FR-008), callee bận 1-1 → 409 busy, accept happy/410 khi ended, decline → ENDED(declined) + message call, cancel bởi non-initiator → 403; trace FR trong comment
- [x] T024 [P] [US1] Integration test `chat-backend/.../livekit/LivekitWebhookControllerIT.java`: chữ ký sai → 401; `participant_joined` → call ACTIVE; `room_finished` → ENDED(completed) + đúng 1 message dù webhook gửi 2 lần (SC-004)
- [x] T025 [P] [US1] Integration test timeout trong `CallControllerIT` hoặc `CallRingTimeoutJobIT.java`: call RINGING quá hạn → missed + tin nhắn "Cuộc gọi nhỡ" (FR-005)

### Frontend

- [x] T026 [US1] `chat_frontend/lib/features/call/call_state.dart` + `call_controller.dart` (StateNotifier): trạng thái idle/outgoing-ringing/incoming-ringing/connecting/inCall/ended; điều phối `call_repository` + `call_media_service`; xin quyền micro trước khi gọi/nghe (FR-019, dùng `permission_handler`, thiếu quyền → dialog hướng dẫn Settings)
- [x] T027 [US1] `chat_frontend/lib/features/call/incoming_call_overlay.dart`: overlay toàn app qua `rootNavigatorKey` — avatar/tên người gọi, nút nghe/từ chối, tự đóng sau 60s không có ring.stop (chống chuông ma phía client)
- [x] T028 [US1] `chat_frontend/lib/features/call/call_screen.dart` (audio-first) + route `/call/:callId` trong `core/router.dart`: avatar đối phương, trạng thái (đang đổ chuông/đang gọi + thời lượng), nút kết thúc
- [x] T029 [US1] Dispatch trong `chat_frontend/lib/features/chat/global_chat_listener.dart`: `CallInviteEvent` → mở overlay (bỏ qua nếu đang bận), `CallRingStopEvent` → đóng overlay đúng callId (FR-021), `CallStatusEvent` → cập nhật call controller
- [x] T030 [US1] Nút gọi thoại trên AppBar `chat_screen.dart` (DM) → `callController.startCall(conversationId, audio)` → push `/call/:id`
- [x] T031 [US1] `chat_frontend/lib/features/chat/widgets/message_bubble_call.dart` + nhánh `contentType == 'call'` trong `message_bubble.dart`: icon + nhãn theo outcome ("Cuộc gọi thoại · 4:32" / "Cuộc gọi nhỡ" đỏ), bấm để gọi lại
- [x] T032 [P] [US1] Test `chat_frontend/test/features/call/call_controller_test.dart` (mocktail): luồng outgoing→accepted→ended, decline, timeout local
- [x] T033 [P] [US1] Widget test `chat_frontend/test/features/chat/call_bubble_test.dart`: render bubble theo từng outcome

**Checkpoint**: US1 chạy độc lập — MVP demo được (quickstart 4.1–4.7).

---

## Phase 4: User Story 4 — Điều khiển trong cuộc gọi (Priority: P2)

**Goal**: mute/unmute, loa trong/ngoài (mobile), trạng thái reconnect; ngắt cứng >30s.

**Independent Test**: trong cuộc gọi US1 — tắt mic bên kia thấy chỉ báo; bật loa ngoài;
tắt mạng 5s tự nối lại; tắt mạng >30s cuộc gọi kết thúc có tin nhắn.

- [x] T034 [US4] Nút mute + speakerphone trong `chat_frontend/lib/features/call/widgets/call_controls.dart` (gọi `call_media_service`); đồng bộ trạng thái mute cho bên kia qua participant metadata/track muted của LiveKit SDK (FR-009, FR-011)
- [x] T035 [US4] Hiển thị chỉ báo mute của người khác trong `call_screen.dart`/`participant_tile.dart` (icon mic gạch)
- [x] T036 [US4] Trạng thái reconnect trong `call_controller.dart`: lắng nghe `connectionState` từ `call_media_service` → UI "Đang kết nối lại…" (FR-012, SC-005)
- [x] T037 [US4] Backend: xử lý grace 30s — webhook `participant_left` với lý do disconnect đặt `disconnected_at`; `CallRingTimeoutJob` quét participant disconnect quá `reconnect-grace-seconds` → coi như rời hẳn; cả 2 phía rời → ENDED(disconnected) (FR-012, data-model)
- [x] T038 [P] [US4] IT bổ sung trong `LivekitWebhookControllerIT`: disconnect → grace → quay lại kịp giữ ACTIVE; quá hạn → ENDED(disconnected) + tin nhắn ghi thời lượng

**Checkpoint**: cuộc gọi thoại dùng được trong thực tế.

---

## Phase 5: User Story 2 — Video (Priority: P2)

**Goal**: gọi video 1-1, bật/tắt camera giữa chừng, đổi camera trước/sau.

**Independent Test**: acceptance scenarios US2 trong spec (4 kịch bản).

- [x] T039 [US2] Nút gọi video trên AppBar `chat_screen.dart` (mediaType=video); overlay cuộc gọi đến hiển thị rõ loại video (FR-001, FR-002)
- [x] T040 [US2] Render video track trong `chat_frontend/lib/features/call/widgets/participant_tile.dart`: VideoTrackRenderer khi có track, avatar khi camera tắt; layout 1-1 (remote full + local PiP) trong `call_screen.dart`
- [x] T041 [US2] Nút bật/tắt camera + đổi camera trước/sau trong `call_controls.dart` qua `call_media_service` (xin quyền camera lúc bật — FR-010, FR-019); web: đổi camera ẩn nếu không hỗ trợ
- [x] T042 [P] [US2] Widget test `chat_frontend/test/features/call/participant_tile_test.dart`: có track → renderer, camera tắt → avatar

**Checkpoint**: video 1-1 hoàn chỉnh.

---

## Phase 6: User Story 3 — Gọi nhóm (Priority: P3)

**Goal**: gọi trong phòng nhóm — mời tất cả, banner tham gia, vào/rời tự do, tối đa 8,
kick khỏi phòng thì văng khỏi cuộc gọi.

**Independent Test**: quickstart bước 4.8 (3 thiết bị).

- [x] T043 [US3] Backend: nhánh nhóm trong `CallLifecycleService` — invite mọi member (trừ người bận → participant missed), join-khi-đang-active qua POST `/api/calls` trả call sống sẵn có, enforce `max-participants` khi cấp token (422 CALL_FULL — FR-016), ENDED(completed) khi người cuối rời (FR-015), participant `missed` không sinh "cuộc gọi nhỡ" cá nhân (edge case spec)
- [x] T044 [US3] `chat-backend/.../livekit/LivekitRoomClient.java`: WebClient Twirp `RoomService/RemoveParticipant` (token admin ký jjwt) + gọi từ `RoomMembershipService` khi kick member → `CallLifecycleService.removeFromActiveCall` (FR-018)
- [x] T045 [US3] IT bổ sung trong `CallControllerIT` (`@Nested` Gọi nhóm): mời N member, người thứ 9 → 422 (FR-016), người ngoài phòng → 403, join call đang active, kick giữa cuộc → bị remove (FR-018), người cuối rời → completed + 1 tin nhắn
- [x] T046 [US3] `chat_frontend/lib/features/call/widgets/call_banner.dart` + tích hợp `chat_screen.dart`: banner "Cuộc gọi đang diễn ra · N người" từ `CallStatusEvent`/GET active, bấm join (FR-013, FR-014)
- [x] T047 [US3] Lưới participant nhóm trong `call_screen.dart`: grid 2-4-8 ô, tile theo `participant_tile.dart`, sự kiện join/leave từ LiveKit SDK cập nhật realtime
- [x] T048 [P] [US3] Test `chat_frontend/test/features/call/call_banner_test.dart`: hiện/ẩn banner theo call.status, count cập nhật

**Checkpoint**: toàn bộ user story hoàn thành.

---

## Phase 7: Polish & Cross-Cutting

- [x] T049 [P] Cập nhật `docs-app-chat/api.md` (section Call API + mã lỗi mới) và `docs-app-chat/architecture.md` (thành phần LiveKit + ADR ngắn theo research R1/R6)
- [x] T050 [P] Cập nhật `docs-app-chat/roadmap.md`: giai đoạn 1 xong; ghi giai đoạn 2 (CallKit/ConnectionService + FCM push khi app kill) là bước kế tiếp
- [x] T051 `dart format .` + `flutter analyze` sạch (chat_frontend), `mvn verify` xanh (chat-backend)
- [x] T052 Rà bảo mật: không log token LiveKit/secret; `.env` không bị commit; token TTL 120s đúng config; webhook từ chối chữ ký sai (đối chiếu Constitution V)
- [ ] T053 Smoke test thủ công end-to-end theo quickstart.md bước 4 (đủ 8 mục) trên chrome + iPhone thật, ghi kết quả vào PR description
  > ⚠️ Cần người thật với ≥2 thiết bị — chưa thực hiện. Làm theo specs/017-livekit-call/quickstart.md (mục 1-4) trước khi merge/deploy.

---

## Dependencies & thứ tự

- **Phase 1 → Phase 2 → Phase 3 (US1)**: bắt buộc tuần tự.
- **US4 (Phase 4)** phụ thuộc US1. **US2 (Phase 5)** phụ thuộc US1 (+ nút camera của T041 dùng `call_controls.dart` tạo ở T034 — nếu làm US2 trước US4 thì tạo file này ở T041).
- **US3 (Phase 6)** phụ thuộc US1; dùng `participant_tile.dart` của US2 → khuyến nghị sau US2.
- Trong mỗi phase: backend service → controller → IT; frontend state → UI → test. Task đánh [P] chạy song song được.

## Parallel example (Phase 2)

```
Song song sau khi T007 (migration) xong:
  T008 (properties) | T011 (entities/repo) | T012 (DTOs) | T013+T014 (FE events) | T015 (FE models) | T016 (FE repo)
Sau đó: T009→T010 (token service) và T017 (media service).
```

## Implementation Strategy

**MVP = Phase 1 + 2 + 3 (US1)** — gọi thoại 1-1 hoàn chỉnh, demo được, deploy được.
Sau đó tăng dần từng phase; mỗi checkpoint là một điểm dừng/deploy hợp lệ. Nếu cần cắt
scope: dừng sau Phase 4 vẫn là sản phẩm dùng được (thoại có mute/loa/reconnect).

**Tổng**: 53 tasks — Setup 6, Foundational 11, US1 16, US4 5, US2 4, US3 6, Polish 5.
