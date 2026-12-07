# Implementation Plan: Gọi thoại/video trong cuộc trò chuyện (giai đoạn 1 — foreground)

**Branch**: `017-livekit-call` | **Date**: 2026-07-17 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/017-livekit-call/spec.md`

## Summary

Thêm gọi thoại/video 1-1 và nhóm (tối đa 8 người) khi app đang mở. Media chạy qua
**LiveKit self-host** (SFU, một container mới trong compose); **control-plane (mời/đổ
chuông/chấp nhận/từ chối/hủy/nhỡ/bận/kết thúc) do backend Spring Boot làm chủ**, phát
sự kiện realtime qua Centrifugo theo pattern `system:<userId>` sẵn có. Backend cấp
access token JWT vào room LiveKit (tự ký bằng jjwt — cùng khuôn `CentrifugoJwtService`),
giữ trạng thái cuộc gọi trong Postgres và chèn tin nhắn hệ thống `content_type=call`
khi cuộc gọi kết thúc. Chi tiết quyết định: [research.md](research.md).

## Technical Context

**Language/Version**: Java 17 (Spring Boot 3.3.5, Maven) + Dart 3.x (Flutter 3.11+)

**Primary Dependencies**:
- Backend: jjwt 0.12.x (đã có — ký token LiveKit), WebClient + Resilience4j (đã có —
  gọi LiveKit RoomService API khi cần kick), KHÔNG thêm SDK LiveKit (research R2).
- Frontend: `livekit_client` ^2.8 (mới), `permission_handler` (mới nếu chưa có),
  `centrifuge` (đã có — signaling).
- Hạ tầng: image `livekit/livekit-server` v1.x (compose dev + prod).

**Storage**: PostgreSQL — 2 bảng mới `calls`, `call_participants` (Flyway `V43__call.sql`);
metadata tin nhắn cuộc gọi trong JSONB `messages.metadata` (không thêm cột — theo tiền lệ poll).

**Testing**: Backend JUnit 5 + MockMvc `*IT.java` (profile `test`, Postgres local
`chat_test`, TRUNCATE mỗi test — theo khuôn hiện có, không Testcontainers); Frontend
`flutter test` + mocktail (test `_parseEvent`, notifier, widget bubble).

**Target Platform**: iOS + Android + Web (đã chốt ở Clarifications); server Linux VPS
self-host sau nginx TLS.

**Project Type**: Web + mobile app, kiến trúc 3 thành phần hiện có + 1 media server mới.

**Performance Goals**: đổ chuông ≤ 3s; nghe tiếng sau chấp nhận ≤ 3s (SC-001/002);
8 người video đồng thời ổn định (SC-003, egress VPS ~30-35 Mbps worst-case).

**Constraints**: media UDP không qua nginx — mở port 7881/tcp + 7882/udp (+ 3478/udp TURN)
trên firewall VPS; `rtc.use_external_ip: true`. Không lưu nội dung media (FR-020).
Token room TTL ~2 phút, cấp sau khi backend kiểm tra membership + busy + sức chứa (R5).

**Scale/Scope**: quy mô cá nhân/nhóm nhỏ; ≤ 8 người/cuộc gọi; 1 node LiveKit duy nhất.

## Constitution Check

*GATE: theo Constitution v1.0.0 — đánh giá trước Phase 0, tái đánh giá sau Phase 1.*

| Nguyên tắc | Đánh giá |
|---|---|
| I. Code dễ đọc | PASS — tên theo nghiệp vụ (`CallLifecycleService`, `LivekitTokenService`); timeout/limit là config, không magic number. |
| II. Module theo nghiệp vụ | PASS — backend: package `chat/call/` (business) + `livekit/` (hạ tầng, ngang hàng `centrifugo/`); frontend: `features/call/` + `data/call_repository.dart` + `services/call_media_service.dart`; phụ thuộc một chiều giữ nguyên. |
| III. Dễ mở rộng | PASS — config qua `app.call.*` + `livekit.*` (`@ConfigurationProperties`); LiveKit SDK cô lập sau `call_media_service.dart`; webhook idempotent theo `(callId, event)`. |
| IV. Không over-engineer | PASS — không thêm SDK backend khi jjwt đủ (R2); một codepath 1-1/nhóm; không màn hình lịch sử gọi riêng (R7). |
| V. Bảo mật | PASS — API key/secret LiveKit từ env; token room TTL ngắn, grant đúng 1 room; webhook xác thực chữ ký; không log token; FR-017/018 enforce ở backend. |
| VI. Test ở biên | PASS — mọi endpoint `/api/calls/*` + webhook có IT (happy + error); `@DisplayName` tiếng Việt, `@Nested`, trace FR. |
| VII. Vietnamese-first | PASS — spec/plan/tài liệu/DisplayName tiếng Việt. |

**Post-design re-check (sau Phase 1)**: PASS — không vi phạm nào cần ghi vào Complexity Tracking.

## Project Structure

### Documentation (this feature)

```text
specs/017-livekit-call/
├── plan.md              # File này
├── research.md          # Phase 0 — 9 quyết định R1-R9
├── data-model.md        # Phase 1 — bảng calls/call_participants, state machine, metadata
├── quickstart.md        # Phase 1 — chạy dev + smoke test
├── contracts/
│   ├── call-api.yaml            # OpenAPI REST /api/calls/*
│   └── realtime-events.md       # Contract sự kiện Centrifugo call.*
└── tasks.md             # Phase 2 — /speckit-tasks tạo, KHÔNG thuộc plan này
```

### Source Code (repository root)

```text
chat-backend/src/main/java/com/example/chat/
├── livekit/                          # MỚI — hạ tầng LiveKit (ngang hàng centrifugo/)
│   ├── LivekitProperties.java        # @ConfigurationProperties(prefix="livekit"): wsUrl, apiUrl, apiKey, apiSecret, tokenTtlSeconds
│   ├── LivekitTokenService.java      # ký access token JWT HS256 (jjwt), grant roomJoin 1 room
│   ├── LivekitRoomClient.java        # WebClient → Twirp RoomService (RemoveParticipant cho FR-018)
│   └── LivekitWebhookController.java # POST /api/livekit/webhook (participant_joined/left, room_finished)
├── chat/call/                        # MỚI — nghiệp vụ cuộc gọi
│   ├── CallController.java           # /api/calls: create, accept, decline, cancel, leave, GET active
│   ├── CallLifecycleService.java     # state machine RINGING→ACTIVE→ENDED, busy check, publish sự kiện
│   ├── CallRingTimeoutJob.java       # @Scheduled: timeout 60s + dọn participant rớt >30s
│   ├── CallRepository.java, CallParticipantRepository.java
│   ├── CallEntity.java, CallParticipantEntity.java
│   └── CallDtos.java                 # record: CreateCallRequest, CallResponse, JoinInfo(livekitUrl, token), CallRef
├── chat/message/MessageContentType.java   # SỬA — thêm hằng CALL = "call"
├── chat/dm/DmDtos.java                    # SỬA — MessagePayload thêm field callRef (tiền lệ poll)
├── config/AppProperties.java              # SỬA — nested record Call(ringTimeoutSeconds, maxParticipants, reconnectGraceSeconds)
└── resources/
    ├── application.yml                    # SỬA — block livekit: + app.call:
    └── db/migration/V43__call.sql         # MỚI — calls, call_participants

chat_frontend/lib/
├── services/
│   ├── centrifugo_service.dart       # SỬA — 3 ChatEvent mới theo contract: CallInviteEvent,
│   │                                 #        CallRingStopEvent, CallStatusEvent + _parseEvent
│   │                                 #        (accepted/declined/participant/ended gộp trong call.status + ring.stop)
│   └── call_media_service.dart       # MỚI — wrapper livekit_client (connect/mute/camera/speaker/reconnect)
├── data/
│   ├── call_repository.dart          # MỚI — POST create/accept/decline/cancel/leave, GET active
│   └── models/call.dart              # MỚI — Call, CallJoinInfo, CallRef (+ ChatMessage.callRef)
├── features/call/                    # MỚI
│   ├── call_screen.dart              # màn hình trong cuộc gọi (lưới participant, controls)
│   ├── incoming_call_overlay.dart    # overlay đổ chuông toàn app (rootNavigatorKey)
│   ├── call_controller.dart          # StateNotifier điều phối vòng đời phía client
│   ├── call_state.dart
│   └── widgets/ (participant_tile.dart, call_controls.dart, call_banner.dart)
├── features/chat/
│   ├── global_chat_listener.dart     # SỬA — dispatch call.* events → overlay/banner/controller
│   ├── chat_screen.dart              # SỬA — nút gọi trên AppBar + banner "cuộc gọi đang diễn ra"
│   └── widgets/message_bubble_call.dart  # MỚI — bubble tin nhắn cuộc gọi (nhánh mới trong message_bubble.dart)
└── core/router.dart                  # SỬA — GoRoute /call/:callId

Hạ tầng:
├── docker-compose.dev.yml            # SỬA — service livekit (7880, 7881/tcp, 7882/udp, 3478/udp)
├── docker-compose.prod.yml           # SỬA — service livekit + env từ .env
├── livekit/config.yaml               # MỚI — cấu hình LiveKit (port đơn, external_ip, webhook → backend)
├── nginx.conf                        # SỬA — location /livekit/ (khuôn block Centrifugo websocket)
└── .env.example                      # SỬA — LIVEKIT_API_KEY/SECRET/WS_URL/API_URL
```

**Structure Decision**: backend tách 2 package — `livekit/` (hạ tầng, thay được media
server mà không đụng nghiệp vụ) và `chat/call/` (vòng đời cuộc gọi) — đúng khuôn
`centrifugo/` vs `chat/dm/` hiện có. Frontend gói trọn trong `features/call/` +
2 file mới ở `data/`/`services/`; toàn bộ feature xoá được mà không gãy chỗ khác.

## Luồng chính (tham chiếu contracts/)

1. **Bắt đầu gọi**: client `POST /api/calls {conversationId, mediaType}` → backend kiểm
   tra membership (`RoomAccessGuard`/DM suffix) + busy (FR-008) + chưa có call active
   trong conversation (edge case "gọi trùng") → tạo `calls(RINGING)` → publish
   `call.invite` tới `system:<userId>` của từng thành viên khác (khuôn `message.notify`)
   + `call.status` tới kênh conversation (banner) → trả `JoinInfo` cho người gọi
   (join LiveKit ngay, chờ trong room).
2. **Đổ chuông đa thiết bị (FR-021)**: mọi thiết bị nhận `call.invite` qua `system:`;
   khi một thiết bị accept/decline, backend publish `call.ring.stop {reason}` — các
   thiết bị còn lại tự đóng overlay.
3. **Chấp nhận**: `POST /api/calls/{id}/accept` → verify + cấp `JoinInfo` → client join
   room LiveKit → webhook `participant_joined` xác nhận → call sang `ACTIVE`.
4. **Kết thúc**: người rời cuối (webhook `participant_left`/`room_finished`) hoặc
   decline/cancel/timeout → backend chốt outcome + duration → chèn message
   `content_type=call` qua pipeline message hiện có (`jdbcSave` + `OutboxService`) →
   client render bubble + banner tắt.
5. **Kick khỏi phòng khi đang gọi (FR-018)**: `RoomMembershipService` gọi thêm
   `CallLifecycleService.removeFromActiveCall(userId, roomId)` → `LivekitRoomClient.removeParticipant`.

## Complexity Tracking

> Không có vi phạm Constitution Check nào cần justify.
