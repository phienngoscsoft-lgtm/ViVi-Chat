---
description: "Task list cho feature 004 Typing Indicator"
---

# Tasks: Typing Indicator (DM)

**Input**: Design documents từ `/specs/004-typing-indicator/`

**Prerequisites**: [plan.md](./plan.md), [spec.md](./spec.md), [research.md](./research.md), [data-model.md](./data-model.md), [contracts/typing-api.yaml](./contracts/typing-api.yaml), [quickstart.md](./quickstart.md)

**Tests**: Có — theo CLAUDE.md "Definition of Done" yêu cầu test ở biên (≥ 1 IT happy + ≥ 1 error cho mỗi endpoint công khai, widget test cho UI mới). Test tasks được sinh tường minh dưới đây.

**Organization**: Tasks chia theo user story để mỗi story có thể implement / test / demo độc lập. Mỗi P1 đều là MVP slice.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: chạy song song được (file khác nhau, không phụ thuộc task chưa xong).
- **[Story]**: gắn task vào user story (US1, US2, US3) để truy vết.
- Mọi task ghi rõ **đường dẫn file** trong description.

## Path Conventions (theo plan.md §Project Structure)

- Backend Java: `chat-backend/src/main/java/com/example/chat/...`
- Backend test: `chat-backend/src/test/java/com/example/chat/...`
- Frontend Dart: `chat_frontend/lib/...`
- Frontend test: `chat_frontend/test/...`
- Centrifugo config: `centrifugo-config/config.json`
- Docs: `docs-app-chat/*.md`

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Khởi tạo skeleton package + cấu hình hạ tầng dùng chung cho mọi US.

- [x] T001 Tạo package backend `chat-backend/src/main/java/com/example/chat/chat/typing/` (mkdir + package-info hoặc chỉ tạo 4 file rỗng làm placeholder ở các task sau)
- [x] T002 [P] Thêm namespace `typing` vào `centrifugo-config/config.json` đúng cấu hình ở [data-model.md §5.2](./data-model.md) (allow_subscribe_for_client=true, allow_publish_for_client=false, presence=false, join_leave=false, history_size=0, history_ttl="0s", force_recovery=false). Verify bằng `make down && make up` không lỗi parse config.
- [x] T003 [P] Mở rộng `chat-backend/src/main/java/com/example/chat/config/AppProperties.java` thêm nested record `Typing(int debounceSeconds, int clientTimeoutSeconds)`; thêm static `defaultTyping()` trả `new Typing(2, 3)`; thêm vào constructor + getter của `AppProperties` (parameter mới).
- [x] T004 [P] Cập nhật `chat-backend/src/main/resources/application.yml` (và `application-dev.yml` nếu có override) thêm block:
  ```yaml
  app:
    typing:
      debounce-seconds: 2
      client-timeout-seconds: 3
  ```

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Hạ tầng backend (DTO, rate-limiter, service, controller) + parser frontend Centrifugo cho event `typing`. Mọi US đều phụ thuộc các task này.

**⚠️ CRITICAL**: Không bắt đầu US1/US2/US3 trước khi Phase 2 xong.

### Backend

- [x] T005 [P] Tạo `chat-backend/src/main/java/com/example/chat/chat/typing/TypingDtos.java` với record `TypingEventPayload(String type, String userId, long ts)` (constructor compact: `if (!"typing".equals(type)) throw IllegalArgumentException`). KHÔNG có request body record — endpoint không nhận body.
- [x] T006 [P] Tạo `chat-backend/src/main/java/com/example/chat/chat/typing/TypingRateLimiter.java` theo spec ở [data-model.md §1](./data-model.md): `@Component`, field `ConcurrentHashMap<TypingKey, Instant> lastEmit`, public `boolean tryAcquire(String userId, String dmKey, Instant now)`, `@Scheduled(fixedDelay = 60_000)` janitor xoá entry > 60s. Nested record `TypingKey(String userId, String dmKey)`. Inject `AppProperties` để đọc `debounceSeconds`.
- [x] T007 Tạo `chat-backend/src/main/java/com/example/chat/chat/typing/TypingService.java` (`@Service`, `@RequiredArgsConstructor`, `@Slf4j`). Method `Mono<Void> publishTyping(String callerId, String peerId)` thực hiện:
  1. Nếu `peerId.equals(callerId)` → `throw ApiException.badRequest("Cannot send typing to self")`.
  2. Nếu `!userRepository.existsById(peerId)` → `throw ApiException.notFound("Peer not found")`.
  3. `dmKey = ChannelNames.dmKey(callerId, peerId)`.
  4. Nếu `!rateLimiter.tryAcquire(callerId, dmKey, Instant.now())` → log INFO "typing.drop user={} dm={}" + `return Mono.empty()`.
  5. `payload = new TypingEventPayload("typing", callerId, System.currentTimeMillis())`.
  6. `channel = "typing:dm:" + dmKey`.
  7. `centrifugoClient.publish(channel, payload).then()` — fire-and-forget (.then() để mất kết quả Map nhưng giữ Mono<Void>).
- [x] T008 Tạo `chat-backend/src/main/java/com/example/chat/chat/typing/TypingController.java` (`@RestController`, `@RequestMapping("/api/chat/dm")`). Endpoint:
  ```java
  @PostMapping("/{peerId}/typing")
  @ResponseStatus(HttpStatus.NO_CONTENT)
  public Mono<Void> sendTyping(
      @PathVariable String peerId,
      @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
  ) {
      if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
      return typingService.publishTyping(userId, peerId);
  }
  ```
  Không có body validation (endpoint không nhận body).

### Frontend

- [x] T009 [P] Tạo `chat_frontend/lib/data/models/typing_event.dart` với class `TypingEvent { final String userId; final int ts; const TypingEvent({required this.userId, required this.ts}); factory TypingEvent.fromJson(Map<String, dynamic> json) => ... }`. KHÔNG cần `freezed`/`equatable` — class nhỏ, immutable, đủ dùng.
- [x] T010 [P] Tạo `chat_frontend/lib/data/typing_repository.dart`:
  ```dart
  final typingRepositoryProvider = Provider<TypingRepository>((ref) =>
      TypingRepository(ref.watch(apiClientProvider)));
  class TypingRepository {
    final ApiClient _api;
    TypingRepository(this._api);
    Future<void> sendTyping(String peerId) async {
      await _api.post('/api/chat/dm/$peerId/typing'); // 204 no content
    }
  }
  ```
  Nếu `_api.post` raise lỗi (mạng/401/404), bắt + log qua `developer.log` rồi nuốt — typing không nên crash UI.
- [x] T011 Mở rộng `chat_frontend/lib/services/centrifugo_service.dart`:
  - Thêm class `ChatTypingEvent extends ChatEvent` với `final String userId; final int ts;`.
  - Trong `_parseEvent`, thêm nhánh `if (type == 'typing') return ChatTypingEvent(userId: ..., ts: ...);` đặt trước `return ChatMessageEvent(...)` (mặc định fallback).
  - Thêm method `Stream<ChatEvent> subscribeTyping(String channel) async*` HOẶC tái sử dụng `subscribeDm` cho kênh `typing:dm:*` (xem ghi chú trong file: chỉ cần channel khác là OK vì `_parseEvent` đã fan-out theo `type`). **Khuyến nghị**: tái sử dụng `subscribeDm` rename thành `subscribeChannel` (vì giờ subscribe cả `chat:dm:*` và `typing:dm:*`) — nhưng nếu refactor risk lớn thì giữ `subscribeDm` và thêm method `subscribeTyping` là alias gọi cùng implementation.

### Tests biên (yêu cầu DoD)

- [x] T012 [P] Tạo `chat-backend/src/test/java/com/example/chat/chat/typing/TypingRateLimiterTest.java` (unit, không cần Spring context). Cover:
  - `@DisplayName("Lần đầu acquire → trả true")` `firstAcquire_returnsTrue`.
  - `@DisplayName("Acquire lần 2 trong cửa sổ 2s → trả false")` `secondAcquireWithinWindow_returnsFalse`.
  - `@DisplayName("Acquire lần 2 sau 2.1s → trả true")` `secondAcquireAfterWindow_returnsTrue`.
  - `@DisplayName("2 user khác nhau cùng dm → 2 bucket độc lập")` `twoUsersSameDm_independentBuckets`.
  - `@DisplayName("Janitor xoá entry > 60s")` `janitor_removesStaleEntries` — gọi method `cleanup(now)` trực tiếp (expose package-private để test).
- [x] T013 [P] Tạo `chat-backend/src/test/java/com/example/chat/chat/typing/TypingControllerIT.java` (`@SpringBootTest` + `@AutoConfigureMockMvc` + Testcontainers Postgres, `@MockBean CentrifugoClient`). `@Nested` theo nhóm. Cover:
  - **Happy**: `@DisplayName("Caller hợp lệ → 204, CentrifugoClient.publish được gọi đúng channel typing:dm:<minId>_<maxId>")` `sendTyping_validCaller_returns204AndPublishes`.
  - **Rate-limit drop**: `@DisplayName("Gọi 2 lần liên tiếp < 2s → cả 2 trả 204 nhưng publish chỉ gọi 1 lần")` `sendTyping_twiceWithinWindow_publishesOnlyOnce`.
  - **Self**: `@DisplayName("peerId == caller → 400 BAD_REQUEST")` `sendTyping_selfPeer_returns400`.
  - **Peer không tồn tại**: `@DisplayName("peerId không tồn tại → 404 NOT_FOUND")` `sendTyping_unknownPeer_returns404`.
  - **Thiếu token**: `@DisplayName("Thiếu Authorization header → 401 UNAUTHORIZED")` `sendTyping_missingToken_returns401`.

**Checkpoint Phase 2**: Backend POST endpoint trả 204 đúng quy ước, rate-limiter test xanh, IT xanh. Frontend đã parse được `ChatTypingEvent`. Sẵn sàng chạy 3 US song song.

---

## Phase 3: User Story 1 - Nhìn thấy đối phương đang soạn tin (Priority: P1) 🎯 MVP

**Goal**: Khi user A bắt đầu gõ, user B (đang mở DM A↔B) nhìn thấy chỉ báo "A đang soạn tin..." trong < 1s. Chỉ báo không nháy khi A gõ liên tục.

**Independent Test**: Mở 2 trình duyệt (A, B) cùng vào DM A↔B; gõ ở A → thấy chỉ báo ở B trong < 1s. Verify thêm bằng kịch bản US1/AS-1, AS-2, AS-3 trong [quickstart.md](./quickstart.md).

### Implementation for User Story 1

- [x] T014 [P] [US1] Tạo `chat_frontend/lib/features/chat/state/typing_notifier.dart`:
  - `class TypingState { final Set<String> userIds; final int version; const TypingState({this.userIds = const {}, this.version = 0}); TypingState copyWith(...); }`
  - `class TypingNotifier extends StateNotifier<TypingState> { final String myId; final Map<String, Timer> _timers = {}; final Duration timeout = const Duration(seconds: 3); ... }`
  - Method `onTypingEvent(String userId, int ts)`:
    - `if (userId == myId) return;`
    - Add userId vào `state.userIds` (`state = state.copyWith(userIds: {...state.userIds, userId}, version: state.version + 1)`).
    - Cancel timer cũ của userId nếu có; start `Timer(timeout, () => _remove(userId))`.
  - Method `_remove(String userId)`: xoá khỏi set + cancel timer + tăng version.
  - Method `dispose()`: cancel all timers + super.dispose().
  - Provider: `final typingNotifierProvider = StateNotifierProvider.family<TypingNotifier, TypingState, String>((ref, channel) { ... })` — `channel` là kênh `typing:dm:<dmKey>`. (Method `onMessageReceived` + `clearAll` + listen state stream sẽ thêm ở US2.)
- [x] T015 [P] [US1] Tạo `chat_frontend/lib/features/chat/widgets/typing_indicator.dart`:
  - `class TypingIndicator extends StatelessWidget { final Iterable<String> userIds; ... }`
  - Build: nếu `userIds.isEmpty` → `return const SizedBox.shrink();`
  - Nếu 1 user: `Text("${userIds.first} đang soạn tin...")` + 3 chấm chạy animation (`AnimatedDots` widget riêng nhỏ trong cùng file).
  - Nếu nhiều user (sẽ rare ở DM 1-1 nhưng vẫn handle): `Text("${userIds.length} người đang soạn tin...")`.
  - Style: dùng `AppColors.textSecondary` + padding 8px ngang, 4px dọc, đặt phía trên `MessageComposer`.
- [x] T016 [US1] Mở rộng `chat_frontend/lib/features/chat/widgets/message_composer.dart`:
  - Thêm prop `final VoidCallback? onTyping;` vào constructor.
  - Trong `_ctrl.addListener(...)` ở `initState`, sau khi check `_hasText`, gọi `widget.onTyping?.call();` mỗi khi `_ctrl.text` thay đổi và non-empty. Parent (ChatScreen) chịu trách nhiệm debounce.
- [x] T017 [US1] Wire `chat_frontend/lib/features/chat/chat_screen.dart`:
  - Build `_typingChannel = 'typing:dm:${ChannelNames.dmKey(_myId, peerId)}'` (đã có hàm `dmKey` ở `ChannelNames`).
  - Subscribe stream `subscribeDm(_typingChannel)` (hoặc `subscribeTyping` nếu T011 chọn cách tách method). Khi nhận `ChatTypingEvent`, gọi `ref.read(typingNotifierProvider(_typingChannel).notifier).onTypingEvent(e.userId, e.ts)`.
  - Thêm field `DateTime? _lastTypingEmitAt`; biến `_typingDebounce = const Duration(seconds: 2)`. Hàm `_handleTyping()` (gọi từ `MessageComposer.onTyping`):
    ```dart
    final now = DateTime.now();
    if (_lastTypingEmitAt == null ||
        now.difference(_lastTypingEmitAt!) >= _typingDebounce) {
      _lastTypingEmitAt = now;
      ref.read(typingRepositoryProvider).sendTyping(peerId);
    }
    ```
  - Truyền `onTyping: _handleTyping` vào `MessageComposer`.
  - Trong cây widget, đặt `TypingIndicator(userIds: ref.watch(typingNotifierProvider(_typingChannel)).userIds)` ngay phía trên `MessageComposer`.
- [x] T018 [P] [US1] Tạo `chat_frontend/test/features/chat/widgets/typing_indicator_test.dart`:
  - `testWidgets("Empty set → SizedBox.shrink, không text", ...)`
  - `testWidgets("1 user → hiển thị 'alice đang soạn tin...'", ...)`
  - `testWidgets("3 user → hiển thị '3 người đang soạn tin...'", ...)`
- [x] T019 [P] [US1] Tạo `chat_frontend/test/features/chat/typing_notifier_test.dart` với group "US1":
  - `test("onTypingEvent thêm userId vào set", ...)`
  - `test("onTypingEvent với userId == myId thì bỏ qua", ...)` (verify FR-005).
  - `test("Sau 3s timer fire → userId tự bị xoá", ...)` — dùng `fake_async` (`package:fake_async`).
  - `test("Reset timer khi nhận event mới cho cùng userId", ...)` — gửi event tại 0s + 2s, kiểm tra ở 3s vẫn còn, ở 5s mới biến mất.

**Checkpoint US1**: Chỉ báo hiển thị < 1s khi đối phương gõ, không nháy, không leak sang user thứ 3. Kịch bản US1 trong [quickstart.md](./quickstart.md) PASS.

---

## Phase 4: User Story 2 - Chỉ báo tự ẩn đúng lúc (Priority: P1)

**Goal**: Chỉ báo ẩn 3-5s sau khi đối phương ngưng gõ; ẩn ngay khi tin được gửi hoặc khi mất kết nối realtime.

**Independent Test**: Bám theo US2/AS-1..AS-4 trong [quickstart.md](./quickstart.md): ngưng gõ → ẩn 3-5s; gửi tin → ẩn ngay; ngắt mạng → ẩn ngay; xoá hết text → vẫn theo timeout.

### Implementation for User Story 2

- [x] T020 [US2] Mở rộng `TypingNotifier` (`chat_frontend/lib/features/chat/state/typing_notifier.dart`):
  - Thêm method `onMessageReceived(String fromUserId)`: gọi `_remove(fromUserId)` ngay (cancel timer + xoá khỏi set).
  - Thêm method `clearAll()`: cancel all timers + `state = TypingState(userIds: {}, version: state.version + 1)`.
  - Trong constructor, nhận thêm param `Stream<CentrifugoState> stateStream`; subscribe và khi `state != CentrifugoState.connected` thì gọi `clearAll()`. Lưu `StreamSubscription` để hủy ở `dispose()`.
- [x] T021 [US2] Cập nhật wiring `chat_frontend/lib/features/chat/chat_screen.dart`:
  - Khi nhận `ChatMessageEvent` từ stream chính `subscribeDm(_chatChannel)`, gọi thêm `ref.read(typingNotifierProvider(_typingChannel).notifier).onMessageReceived(event.message.from)`.
  - Khi xây notifier qua `family`, truyền `stateStream: ref.read(centrifugoServiceProvider).stateStream` vào constructor (qua provider builder).
- [x] T022 [P] [US2] Mở rộng `chat_frontend/test/features/chat/typing_notifier_test.dart`, group "US2":
  - `test("onMessageReceived xoá user khỏi set ngay, cancel timer", ...)`.
  - `test("Centrifugo state != connected → clearAll", ...)` — push fake stream `disconnected`, `failed`, `connecting`; mỗi trường hợp verify set rỗng.
  - `test("Sau khi reconnect (state=connected), notifier KHÔNG tự restore", ...)`.

**Checkpoint US2**: Chỉ báo ẩn đúng cả 4 nhánh (timeout, gửi tin, mất kết nối, xoá text); kịch bản US2 trong [quickstart.md](./quickstart.md) PASS.

---

## Phase 5: User Story 3 - Tách biệt theo cuộc trò chuyện (Priority: P2)

**Goal**: Khi user B chuyển giữa nhiều DM, chỉ báo của DM nào chỉ thuộc về DM đó. Không leak chỉ báo của DM khác lên màn đang mở.

**Independent Test**: Bám theo US3/AS-1, AS-2 trong [quickstart.md](./quickstart.md): mở 3 user A, B, D. B mở DM với A. A và D cùng gõ. Trên màn `bob`-with-`alice` chỉ thấy "alice đang soạn", không thấy "carol". Đổi DM của B sang carol → chỉ báo "alice" biến mất, thấy "carol đang soạn".

### Implementation for User Story 3

- [x] T023 [US3] Verify `typingNotifierProvider` là `StateNotifierProvider.family<..., String>` theo channel (đã set ở T014). Trong `chat_frontend/lib/features/chat/chat_screen.dart`, đảm bảo:
  - Khi `ChatScreen.dispose()`, hủy `StreamSubscription` cho `subscribeDm(_typingChannel)` để notifier không nhận event sau khi user rời màn.
  - Khi navigate sang DM khác, `family` tự tạo notifier mới cho channel mới → state hoàn toàn cô lập.
- [x] T024 [US3] Trong `ChatScreen`, khi mount với channel mới (rebuild do peerId thay đổi), thêm `ref.invalidate(typingNotifierProvider(_oldTypingChannel))` để release timers của notifier cũ. Test bằng debug print không thấy timer cũ tiếp tục fire.
- [x] T025 [P] [US3] Mở rộng `chat_frontend/test/features/chat/typing_notifier_test.dart`, group "US3":
  - `test("Hai notifier khác channel có state độc lập", ...)` — tạo 2 notifier qua `family('typing:dm:alice_bob')` và `family('typing:dm:bob_carol')`, gửi event vào notifier 1, verify notifier 2 vẫn rỗng.

**Checkpoint US3**: Chuyển DM thấy đúng chỉ báo của từng cuộc, không leak. Kịch bản US3 trong [quickstart.md](./quickstart.md) PASS.

---

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: Tài liệu, format, smoke test, đảm bảo Definition of Done.

- [x] T026 [P] Cập nhật `docs-app-chat/api.md` thêm section "Typing" với:
  - Mô tả endpoint `POST /api/chat/dm/{peerId}/typing` (auth required, body rỗng, 204).
  - Bảng các lỗi: 400 (self), 401, 404.
  - Lưu ý "drop bởi rate-limit cũng trả 204".
- [x] T027 [P] Cập nhật `docs-app-chat/centrifugo-integration.md`:
  - Trong bảng "Đặt tên kênh", thêm hàng "Typing | `typing:dm:{minId}_{maxId}` | `typing:dm:u001_u002`".
  - Thêm section "Namespace `typing`" mô tả config (history_size=0, force_recovery=false, …) — copy từ [data-model.md §5.2](./data-model.md).
  - Cập nhật ví dụ Flutter client subscribe để bao gồm channel typing.
- [x] T028 [P] Cập nhật `docs-app-chat/roadmap.md`:
  - Tick `[x]` cho mục "Typing: publish event typing vào kênh phụ" trong Giai đoạn 4.
  - Thêm dòng "Subscribe-token cho mọi kênh `chat:*` + `typing:*`" vào backlog "Bảo mật cần làm trước production" (xem [research.md R7](./research.md)).
- [x] T029 Chạy format + build kiểm tra:
  - `cd chat_frontend && dart format .`
  - `cd chat_frontend && flutter analyze`
  - `cd chat_frontend && flutter test`
  - `cd chat-backend && ./mvnw -DskipTests=false test`
  - `cd chat-backend && ./mvnw -DskipTests package`
- [x] T030 Chạy quickstart.md thủ công: 3 US (P1+P1+P2) + smoke test (gửi/nhận tin, reaction, pin/unpin, recall vẫn xanh) + backend health-check curl (5 case). Tick ✅ vào [quickstart.md "Definition of Done"](./quickstart.md).
- [x] T031 Cập nhật [`specs/004-typing-indicator/checklists/requirements.md`](./checklists/requirements.md) các item "Feature Readiness" vẫn tick sau implementation; thêm note "Implemented at <commit-sha>".

---

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1 (Setup)**: Bắt đầu ngay. T001 sequential; T002, T003, T004 song song.
- **Phase 2 (Foundational)**: Sau khi Setup xong. Tự bên trong: T005 + T006 song song; T007 phụ thuộc T005 + T006; T008 phụ thuộc T007. T009, T010 song song (FE). T011 phụ thuộc T009. T012 song song T005+T006. T013 phụ thuộc T007+T008. **BLOCKS** US1/US2/US3.
- **Phase 3 (US1)**: Sau khi Foundational xong. T014, T015, T018, T019 song song (file riêng); T016 phụ thuộc T015 (sử dụng widget?), thực tế T016 chỉ sửa MessageComposer thêm prop nên độc lập với T015. T017 phụ thuộc T014, T015, T016, T011, T010.
- **Phase 4 (US2)**: Sau Phase 3 vì T020 mở rộng cùng file `typing_notifier.dart` đã tạo ở T014. T021 phụ thuộc T020 + T017.
- **Phase 5 (US3)**: Sau Phase 4. T023, T024 phụ thuộc T017, T021. T025 song song.
- **Phase 6 (Polish)**: Sau Phase 5. T026, T027, T028 song song. T029 sau khi mọi code xong. T030 sau T029. T031 cuối cùng.

### User Story Dependencies

- **US1 (P1)**: chỉ phụ thuộc Phase 2. Có thể implement độc lập.
- **US2 (P1)**: phụ thuộc US1 (mở rộng `TypingNotifier` đã tạo ở T014, `ChatScreen` đã wire ở T017). KHÔNG hoàn toàn parallel với US1 vì sửa cùng file. Có thể song song bởi 1 dev nếu chia commit theo phase.
- **US3 (P2)**: phụ thuộc US1 + US2 (provider family đã đúng từ T014, dispose lifecycle ở T023/T024 đè lên T017). Tương tự, song song theo cùng file → cùng dev xử lý.

### Within Each User Story

- Tests có thể viết trước implementation (pattern theo CLAUDE.md "Test backend — mô tả rõ"); với FE, viết widget test trước khi nhúng vào màn chính (T018 trước T017).
- Notifier (T014) trước widget (T015) là khuyến nghị nhẹ — code song song được vì file riêng, chỉ khi wire ở T017 mới cần cả hai sẵn sàng.

### Parallel Opportunities

- Setup: T002 + T003 + T004 song song (file khác nhau).
- Foundational: T005 + T006 + T009 + T010 + T012 song song. T011 không song song với T009 (cùng file Dart? — T009 tạo `typing_event.dart`, T011 sửa `centrifugo_service.dart` → khác file, vẫn song song).
- Tests biên (T012, T013) song song với code (T005-T008) — viết test trước, thấy fail rồi implement.
- US1: T014 + T015 + T018 + T019 song song.
- US2: T022 song song với T020-T021.
- US3: T025 song song với T023-T024.
- Polish: T026 + T027 + T028 song song.

---

## Parallel Example: User Story 1

```bash
# Sau khi Phase 2 hoàn thành, mở 4 terminal/agent song song:
Task: "T014 [US1] Tạo TypingNotifier (skeleton US1) trong chat_frontend/lib/features/chat/state/typing_notifier.dart"
Task: "T015 [US1] Tạo TypingIndicator widget trong chat_frontend/lib/features/chat/widgets/typing_indicator.dart"
Task: "T018 [US1] Viết widget test trong chat_frontend/test/features/chat/widgets/typing_indicator_test.dart"
Task: "T019 [US1] Viết notifier test (group US1) trong chat_frontend/test/features/chat/typing_notifier_test.dart"

# Sau khi 4 task trên xong, tiếp tục sequential:
Task: "T016 [US1] Mở rộng MessageComposer thêm onTyping prop"
Task: "T017 [US1] Wire chat_screen.dart subscribe typing channel + debounce + nhúng TypingIndicator"
```

---

## Implementation Strategy

### MVP First (US1 + US2 vì cùng P1)

1. Hoàn tất Phase 1 (Setup) — ~30 phút.
2. Hoàn tất Phase 2 (Foundational) — ~3-4 giờ; verify mọi test xanh.
3. Hoàn tất Phase 3 (US1) — ~2 giờ; chạy quickstart US1 PASS.
4. Hoàn tất Phase 4 (US2) — ~1 giờ; chạy quickstart US2 PASS.
5. **STOP và VALIDATE**: feature đã usable (thấy + tự ẩn). Có thể demo / merge vào main ở mốc này.

### Incremental Delivery

1. Setup + Foundational + US1 → demo "thấy chỉ báo" (chưa ẩn đúng — ghi nhận known issue).
2. + US2 → demo "ẩn đúng" → MVP đủ tiêu chuẩn ship.
3. + US3 → demo "đa cuộc trò chuyện".
4. + Polish → ship release.

### Parallel Team Strategy

Feature nhỏ (~30 task), tối ưu cho 1 dev. Nếu 2 dev:
- Dev A: Phase 2 backend (T005-T008, T012-T013).
- Dev B: Phase 2 frontend (T009-T011) + Phase 3 US1 (T014-T019).
- Sau khi Phase 2 BE xong (Dev A) + Phase 3 (Dev B) — merge và continue US2/US3 cùng nhau.

---

## Notes

- [P] = file khác nhau, không phụ thuộc task chưa xong.
- [US1/US2/US3] = truy vết theo user story trong [spec.md](./spec.md).
- Mỗi user story độc lập kiểm tra được theo kịch bản [quickstart.md](./quickstart.md).
- Test backend phải tuân quy ước CLAUDE.md "Test backend — mô tả rõ" (xem mẫu trong T012, T013): `@DisplayName` tiếng Việt, AAA structure, `@Nested` theo nhóm hành vi, FR trace.
- Sau mỗi task hoặc nhóm task logic, commit (Conventional Commits — `feat(typing):`, `test(typing):`, `chore(typing):`, …). Không skip hooks (`--no-verify`).
- Khi gặp Centrifugo namespace config không reload (cần restart), nhớ chạy lại `make down && make up`.
