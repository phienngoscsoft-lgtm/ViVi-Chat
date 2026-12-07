# Implementation Plan: Typing Indicator (DM)

**Branch**: `004-typing-indicator` | **Date**: 2026-05-18 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/004-typing-indicator/spec.md`

## Summary

Phát chỉ báo "đang soạn tin nhắn..." khi đối phương đang gõ trong DM 1-1, với độ trễ < 1s và độ phù du tuyệt đối (không lưu DB, không lưu history, không replay khi reconnect).

Approach kỹ thuật:
- **Tách kênh Centrifugo riêng**: namespace mới `typing` (không persistent, không recovery, không presence) — kênh `typing:dm:{minId}_{maxId}`. Giữ kênh `chat:` sạch lịch sử tin nhắn.
- **Backend Spring Boot** mở rộng 1 package nghiệp vụ mới `chat/typing/`: `TypingController` (POST endpoint), `TypingService` (orchestration + publish), `TypingRateLimiter` (in-memory bucket per `(userId, dmKey)`, ≥ 2s/lần). Tái sử dụng `CentrifugoClient.publish()` và `ChannelNames.dmKey()`.
- **Frontend Flutter** thêm `TypingRepository`, `TypingNotifier` (Riverpod) với timer-per-user 3s, `TypingIndicator` widget; mở rộng `MessageComposer` với callback `onTyping` (debounce client-side ≥ 2s); mở rộng `CentrifugoService` để subscribe kênh typing và parse `ChatTypingEvent`.
- **Không persist gì**: không Postgres migration, không entity JPA, không file model server-side. Payload chỉ là JSON `{type: "typing", userId, ts}`.
- **Test-first**: `TypingRateLimiterTest` unit, `TypingControllerIT` IT (auth/forbidden/rate-limit), widget test `typing_indicator_test.dart` + `typing_notifier_test.dart`.

## Technical Context

**Language/Version**: Java 17 (backend), Dart 3.x / Flutter 3.11+ (frontend).

**Primary Dependencies**:
- Backend: Spring Boot 3.3.5 (`spring-boot-starter-{web,validation}`), `spring-webflux` (đã có qua `WebClient` của CentrifugoClient), Lombok.
- Frontend: `flutter_riverpod`, `go_router`, `http`, `centrifuge`.
- Centrifugo v6 — yêu cầu cập nhật `centrifugo-config/config.json` thêm namespace `typing`.

**Storage**: **N/A** — typing là sự kiện phù du, không persist Postgres, không cache Redis, không history Centrifugo. Trạng thái sống duy nhất trong RAM của client (notifier + timer) và "đang đi qua" Centrifugo.

**Testing**:
- Backend: JUnit 5 + MockMvc + AssertJ; `TypingControllerIT` dùng `@SpringBootTest` + Testcontainers (cần Postgres vì AuthFilter cần user repo, dù feature không touch DB). `@MockBean CentrifugoClient` để assert publish được gọi đúng channel + payload. Pattern theo `ReactionControllerIT`, `PinControllerIT` của feature 003.
- Frontend: `flutter_test` + `mocktail` + `ProviderScope.override` để mock `TypingRepository`.

**Target Platform**: Web (Flutter web là target chính); backend chạy JVM Linux server; Centrifugo server-side.

**Project Type**: Web application (frontend Flutter + backend Spring Boot + Centrifugo broker).

**Performance Goals** (trace tới Success Criteria của spec):
- SC-001: 95% sự kiện tới phía nhận < 1 s end-to-end (gõ → publish → broker → render).
- SC-002: Indicator ẩn trong 3–5 s sau khi đối phương ngưng gõ (chốt 3 s timeout).
- SC-006: Tối đa 1 publish / 2 s / cặp (user, DM) — debounce client + rate-limit server cùng strung.
- SC-007: Không tăng độ trễ luồng tin nhắn / reaction / pin / recall hiện hữu > 5% (đo trước/sau bằng chạy benchmark thủ công theo quickstart).

**Constraints**:
- Mọi endpoint mới phải dùng `ApiException` + `ApiError` JSON envelope (xem `common/`).
- Không hard-code TTL/threshold trong code — đẩy lên `AppProperties.Typing` (`app.typing.debounce-seconds=2`, `app.typing.client-timeout-seconds=3`).
- Backend không gọi `CentrifugoClient.publish()` trực tiếp từ controller; phải qua `TypingService`.
- Frontend không gọi `http` hoặc `Centrifuge.client` trực tiếp từ widget; phải qua repository + service.
- Không bật `allow_publish_for_client` cho namespace `typing` (giữ server-authoritative để rate-limit hoạt động).
- Không skip hooks git (`--no-verify`) khi commit.

**Scale/Scope**:
- Phạm vi mã backend: 4 file mới (`TypingController`, `TypingService`, `TypingRateLimiter`, `TypingDtos`) + sửa `AppProperties` thêm nested `Typing` + sửa `centrifugo-config/config.json` thêm namespace.
- Phạm vi mã frontend: 5 file mới (`TypingRepository`, `TypingNotifier`, `TypingIndicator` widget, `ChatTypingEvent` thêm vào `centrifugo_service.dart`, test) + sửa `MessageComposer` (thêm callback), `chat_screen.dart` (wire), `chat_repository.dart` (nếu gom typing vào hoặc tách riêng — tách riêng `TypingRepository`).
- Tests: 1 unit (`TypingRateLimiterTest`) + 1 IT (`TypingControllerIT` với ~5–6 case) backend; 2 widget test frontend.
- Documentation: cập nhật `docs-app-chat/api.md` (1 endpoint mới), `docs-app-chat/centrifugo-integration.md` (namespace `typing` + kênh `typing:dm:...`), `docs-app-chat/roadmap.md` (tick mục typing ở Giai đoạn 4).

## Constitution Check

Constitution của repo chưa được ratify (`.specify/memory/constitution.md` còn ở template). Trong khi chờ constitution chính thức, gate được lấy từ **CLAUDE.md "Nguyên tắc cốt lõi (BẮT BUỘC)"** + tiền lệ feature 001/002/003.

| Gate | Yêu cầu | Trạng thái plan này | Note |
|---|---|---|---|
| **G1. Tách module theo nghiệp vụ** | Mỗi feature là 1 package dưới `com.example.chat`, tự chứa controller/service/repository/dto | ✅ Pass | Thêm package mới `chat/typing/`. Không phình `dm/` |
| **G2. 4 vai trò rõ** | Controller chỉ HTTP, Service business, Repository data, DTO/Entity tách | ✅ Pass | `TypingController` chỉ nhận HTTP → service; `TypingService` cầm logic + rate-limit + publish; `TypingDtos.TypingEventPayload` tách record; không có repository (không persist) |
| **G3. Phụ thuộc 1 chiều** (FE) | `features → data/services → core`, không vòng | ✅ Pass | `features/chat/` import `data/typing_repository.dart` + `services/centrifugo_service.dart`; không ngược lại |
| **G4. Boundary ở interface** | Service phụ thuộc interface, không impl | ✅ Pass | `TypingService` phụ thuộc `CentrifugoClient` (đã có boundary qua component) + `TypingRateLimiter` (in-memory, package-private interface để mock test) |
| **G5. Cấu hình qua application.yml** | Không hard-code limit/TTL | ✅ Pass | `app.typing.debounce-seconds=2`, `app.typing.client-timeout-seconds=3` đẩy vào `AppProperties.Typing` (default + override `application.yml`) |
| **G6. Idempotent ở chỗ cần** | Publish typing idempotent — gọi 2 lần liền trong cùng cửa sổ debounce chỉ phát 1 lần | ✅ Pass | `TypingRateLimiter.tryAcquire(userId, dmKey)` trả false nếu < 2 s từ lần cuối → bỏ qua publish |
| **G7. Test ở biên** | Mọi endpoint công khai ≥1 IT happy + ≥1 error | ✅ Pass | `TypingControllerIT`: 204 happy, 401 missing token, 400 self, 404 peer không tồn tại, smoke rate-limit (drop vẫn 204) |
| **G8. Không over-engineer** | Không abstraction khi chưa có nhu cầu 2 | ✅ Pass | Không tạo "TypingHandler" generic; không "TypingChannel" interface; rate-limiter là ConcurrentHashMap đơn giản (không bring in Bucket4j khi chưa có nhu cầu) |
| **G9. Bảo mật** | Không leak typing sang user thứ 3, không leak password/token | ✅ Pass | Server validate `peerId` tồn tại + (giai đoạn này DM mở mặc định, không cần check membership ngoài việc 2 user đều có thật); kênh `typing:dm:{minId}_{maxId}` rủi ro sniff bằng kênh `chat:dm:*` hiện hữu — xử lý chung ở feature subscribe-token sau (xem research.md R7) |
| **G10. Frontend optimistic + rollback** | Optimistic UI nếu áp dụng | N/A | Typing không có lifecycle "thành công/thất bại" để rollback — chỉ "đã phát hay chưa". Không áp dụng |

**Kết quả Constitution Check**: ✅ PASS — không có vi phạm cần justify.

## Project Structure

### Documentation (this feature)

```text
specs/004-typing-indicator/
├── plan.md              # This file
├── spec.md
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 output (chỉ mô tả entity ephemeral TypingSignal)
├── quickstart.md        # Phase 1 output
├── contracts/
│   └── typing-api.yaml  # Phase 1 output (OpenAPI 3 cho 1 endpoint POST typing)
├── checklists/
│   └── requirements.md  # đã có (do /speckit-specify sinh)
└── tasks.md             # Phase 2 output (/speckit-tasks command — KHÔNG sinh ở plan)
```

### Source Code (repository root)

```text
chat-backend/
├── src/main/java/com/example/chat/
│   ├── chat/
│   │   ├── dm/                          # đã có — không sửa
│   │   └── typing/                      # MỚI
│   │       ├── TypingController.java    # POST /api/chat/dm/{peerId}/typing
│   │       ├── TypingService.java       # validate peer + rate-limit + publish
│   │       ├── TypingRateLimiter.java   # in-memory ConcurrentHashMap<Key, Instant>
│   │       └── TypingDtos.java          # record TypingEventPayload(type, userId, ts)
│   ├── centrifugo/                      # đã có — không sửa CentrifugoClient
│   ├── user/                            # đã có — TypingService dùng UserRepository.existsById(peerId)
│   ├── config/
│   │   └── AppProperties.java           # MỞ RỘNG: thêm nested record Typing(int debounceSeconds, int clientTimeoutSeconds)
│   └── common/                          # đã có — không thay đổi
└── src/test/java/com/example/chat/
    └── chat/typing/
        ├── TypingRateLimiterTest.java   # MỚI — unit test bucket
        └── TypingControllerIT.java      # MỚI — IT 204/400/401/404

centrifugo-config/
└── config.json                          # MỞ RỘNG: thêm namespace "typing" trong channel.namespaces

chat_frontend/
├── lib/
│   ├── data/
│   │   ├── typing_repository.dart       # MỚI — sendTyping(peerId)
│   │   └── models/
│   │       └── typing_event.dart        # MỚI — TypingEvent(userId, ts)
│   ├── services/
│   │   └── centrifugo_service.dart      # MỞ RỘNG: thêm ChatTypingEvent vào sealed ChatEvent + subscribeTyping(channel) hoặc gộp trong subscribeDm theo channel mapping
│   ├── features/
│   │   └── chat/
│   │       ├── chat_screen.dart         # MỞ RỘNG: subscribe kênh typing + wire callback onTyping → repository
│   │       ├── widgets/
│   │       │   ├── message_composer.dart # MỞ RỘNG: thêm prop `onTyping: VoidCallback?` gọi mỗi onChanged (debounce do parent quản)
│   │       │   └── typing_indicator.dart # MỚI — widget hiển thị "X đang soạn..." + animation 3 chấm
│   │       └── state/
│   │           └── typing_notifier.dart  # MỚI — Riverpod StateNotifier giữ Set<String> typingUserIds + Map<String, Timer>
│   └── core/                             # không sửa router
└── test/
    └── features/chat/
        ├── typing_notifier_test.dart    # MỚI — verify add → timer 3s → remove + clear on message
        └── widgets/typing_indicator_test.dart  # MỚI — render text + animation tồn tại

docs-app-chat/
├── api.md                               # cập nhật: thêm section "Typing"
├── centrifugo-integration.md            # cập nhật: namespace `typing` (history_size=0, force_recovery=false), kênh `typing:dm:{minId}_{maxId}`
└── roadmap.md                           # tick "Typing: publish event typing vào kênh phụ" trong Giai đoạn 4
```

**Structure Decision**: Project type "Web application". Backend mở rộng theo nguyên tắc package-per-feature đã chốt trong CLAUDE.md — thêm 1 package `chat/typing/` song song với `chat/dm/`, `chat/pin/`, `chat/reaction/`. Frontend thêm 1 widget + 1 notifier + 1 model + 1 repository theo cấu trúc đã chuẩn, không cross-import giữa các feature folder. Không có module/sub-project mới.

## Complexity Tracking

Không có vi phạm constitution check → bảng trống.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |

## Phase 0 — Outline & Research

Đã sinh [research.md](./research.md). Tóm tắt các quyết định:

1. **Namespace Centrifugo `typing`** (mới, `history_size: 0`, `history_ttl: 0s`, `force_recovery: false`, `presence: false`, `join_leave: false`) tách khỏi namespace `chat`. Lý do: typing là fire-and-forget; nhét cùng kênh `chat:dm:*` sẽ "ô nhiễm" history 24h và làm recovery sau reconnect re-emit cả typing cũ.
2. **Server-authoritative publish (không cho client publish trực tiếp)**: `allow_publish_for_client: false` cho namespace `typing` — đồng nhất với `chat`. Lợi: rate-limit + auth server-side đáng tin, không bị client xấu spam.
3. **Payload schema**: `{ "type": "typing", "userId": "<id>", "ts": <epoch_ms> }`. Không cần `state: start|stop`; timeout phía nhận quyết định ẩn. Đơn giản, idempotent.
4. **Client-side debounce 2s + server-side rate-limit 2s** (cùng ngưỡng): client tự giảm tải; server có "safety net" cho client xấu. In-memory `ConcurrentHashMap<Key, Instant>` đủ cho scale giai đoạn 1 (single-instance backend); chuyển Redis khi scale ngang.
5. **Timeout ẩn phía nhận = 3s**: cân giữa "đối phương đang gõ thật" và "đối phương đã đi". Cùng phổ với Messenger/Zalo (~3–5s). Cấu hình qua `app.typing.client-timeout-seconds`.
6. **"Tin được gửi" → ẩn ngay**: khi `TypingNotifier` nhận `ChatMessageEvent(message.from = X)`, gọi `removeUser(X)` ngay. Đảm bảo SC-003.
7. **Mất kết nối realtime → ẩn ngay**: `TypingNotifier` lắng nghe `CentrifugoState` stream; khi state ≠ `connected`, gọi `clearAll()`. Đảm bảo FR-009.
8. **Subscribe-token tách feature riêng**: trong scope 004 chấp nhận rủi ro sniff "cùng cấp với rủi ro kênh `chat:dm:*` hiện hữu". Subscribe-token cho toàn bộ kênh nhạy cảm sẽ làm chung 1 feature riêng (đề xuất `005-channel-authorization`).
9. **HTTP response code khi rate-limit drop**: trả **204 No Content** ở cả publish thật / drop. Client không cần phân biệt; giảm noise log.
10. **Multi-tab/multi-device**: server set `userId` từ caller JWT (chống giả mạo); client filter `userId != myId` trước khi update notifier (FR-005).

## Phase 1 — Design & Contracts

Artifacts sinh ra cùng plan:

- [data-model.md](./data-model.md) — mô tả entity ephemeral `TypingSignal` + state diagram của `TypingNotifier` ở client + Key schema của `TypingRateLimiter` ở server.
- [contracts/typing-api.yaml](./contracts/typing-api.yaml) — OpenAPI 3.0 cho `POST /api/chat/dm/{peerId}/typing` + shape payload Centrifugo (`type=typing`).
- [quickstart.md](./quickstart.md) — kịch bản thủ công cho mỗi user story (P1 nhìn thấy → P1 tự ẩn → P2 tách biệt cuộc trò chuyện).

### Agent context update

Plan reference trong `CLAUDE.md` cuối file (dòng `Active feature plan: ...`) được cập nhật trỏ tới `specs/004-typing-indicator/plan.md` thay vì `specs/003-message-actions/plan.md`.

## Post-Design Constitution Re-check

Sau Phase 1:

- **G1, G2, G3**: 1 package backend `chat/typing/` với 4 file tách rõ vai trò. Frontend 5 file mới đúng tầng `data/`, `services/`, `features/chat/`. Không cross-import giữa features.
- **G4**: `TypingService` phụ thuộc `CentrifugoClient` (component) + `TypingRateLimiter` (component có interface package-private để inject fake trong test).
- **G5**: `app.typing.debounce-seconds=2` + `app.typing.client-timeout-seconds=3` đẩy vào `AppProperties.Typing` + có default trong `defaultTyping()`.
- **G6**: `TypingRateLimiter.tryAcquire(userId, dmKey)` idempotent — call nhiều lần trong cửa sổ chỉ thành công 1.
- **G7**: `TypingControllerIT` có happy 204 + 401 missing token + 400 self + 404 peer không tồn tại; `TypingRateLimiterTest` unit cho bucket. Tổng 4–5 case là đủ.
- **G8**: Không Bucket4j, không Redis, không "TypingEventBus" generic — code thẳng theo nhu cầu.
- **G9**: Server từ chối nếu `peerId == self` hoặc peer không tồn tại; payload publish KHÔNG chứa text/preview tin nhắn (chỉ `userId + ts`); log không in `peerId` ở mức DEBUG.
- **G10**: N/A — không có optimistic UI.

**Result**: ✅ PASS — vẫn không có vi phạm.

---

## Stop Point

Plan dừng ở đây. Bước kế tiếp: `/speckit-tasks` để sinh `tasks.md` chia 3 user story (P1 nhìn thấy / P1 tự ẩn / P2 tách biệt cuộc) thành dependency-ordered tasks. KHÔNG chạy implement trong scope `/speckit-plan`.
