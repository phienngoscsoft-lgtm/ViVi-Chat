---

description: "Task list for feature 002 — DM Conversations & User Discovery"
---

# Tasks: DM Conversations & User Discovery

**Input**: Design documents from `/specs/002-dm-conversations-ux/`

**Prerequisites**: [plan.md](./plan.md), [spec.md](./spec.md), [research.md](./research.md), [data-model.md](./data-model.md), [contracts/dm-discovery-api.yaml](./contracts/dm-discovery-api.yaml), [quickstart.md](./quickstart.md)

**Tests**: BẮT BUỘC. Spec yêu cầu trong **FR-026** ("Mọi endpoint phía server thuộc luồng DM MUST có ít nhất một integration test cho nhánh thành công và một test cho nhánh từ chối/validation") và **SC-006** (4 endpoint DM có IT chạy xanh, bao gồm 400/401/404).

**Organization**: Tasks gộp theo user story để mỗi story có thể implement + test + deploy độc lập. Cả 2 story đều là P1 (MVP đầy đủ là US1 + US2).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Có thể chạy song song (khác file, không phụ thuộc task chưa xong).
- **[Story]**: `[US1]` hoặc `[US2]` cho task thuộc một story; phase Setup / Foundational / Polish không có label.
- Mọi task có đường dẫn file cụ thể.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Đảm bảo branch & working tree sẵn sàng. Không có dependency mới phải cài.

- [x] T001 Đảm bảo branch hiện tại là `002-dm-conversations-ux`; commit hoặc stash các file đang dirty từ bug fix trước (HMAC + history Postgres) trên một commit/branch riêng để không trộn lẫn vào feature này. Đối chiếu `git status` đầu kỳ vs cuối kỳ của feature 002. **Branch đã đúng. 13 file dirty từ bug fix sẽ ở lại trên branch này; user tự quyết định cách tách (CLAUDE.md cấm auto-commit).**
- [x] T002 [P] Đọc `chat-backend/src/test/java/com/example/chat/auth/AuthControllerIT.java` để tái sử dụng base class Testcontainers Postgres (`@SpringBootTest` + `@DynamicPropertySource`). **Pattern: `@SpringBootTest + @AutoConfigureMockMvc + @ActiveProfiles("test") + @Testcontainers` với `PostgreSQLContainer<>("postgres:16-alpine")` qua `@ServiceConnection`. `@BeforeEach` clean DB. `application-test.yml` đã có `spring.datasource.url=jdbc:tc:postgresql:16-alpine:///chat_test` (Testcontainers JDBC URL).**

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Verify hạ tầng DB đủ cho query LATERAL JOIN. Không có bảng/feature mới ở phase này; chỉ thêm index nếu thiếu.

**⚠️ CRITICAL**: Phase 2 phải xong trước khi viết IT cho `ConversationsController` để tránh false-positive về perf hoặc plan EXPLAIN sai.

- [x] T003 Verify index hỗ trợ subquery LATERAL `messages(conversation_id, created_at DESC)`. **Index ĐÃ CÓ: `idx_messages_conversation_created_desc btree (conversation_id, created_at DESC)`. Bonus: cũng đã có unique constraint `uniq_messages_sender_client_id (sender_id, client_message_id) WHERE client_message_id IS NOT NULL` — DB-level idempotency.**
- [x] T004 (Conditional, depends on T003) **SKIPPED — index đã tồn tại sẵn từ V1__init.sql. Không cần migration mới.**

**Checkpoint**: Foundation ready — cả US1 và US2 có thể bắt đầu song song.

---

## Phase 3: User Story 1 — Bắt đầu cuộc trò chuyện mới (Priority: P1) 🎯 MVP

**Goal**: Người dùng đã đăng nhập có thể tìm kiếm một thành viên khác bằng username/displayName, mở chat với người đó, và gửi tin nhắn đầu tiên. Đồng thời backfill IT cho luồng DM hiện có (`send`, `history`) để đảm bảo regression-free.

**Independent Test**: Theo [quickstart.md > 1. Story P1.1](./quickstart.md) — tạo Alice & Bob, login Alice, gõ "bo" trong UserSearchScreen, chọn Bob, gửi "hello bob"; verify (a) UI hiển thị tin ngay, (b) `curl /api/users/search?q=bo` trả Bob (loại trừ Alice), (c) retry `POST .../messages` cùng `clientMessageId` trả về cùng `id`.

### Tests for User Story 1 ⚠️

> **NOTE: Viết tests TRƯỚC khi có implementation (TDD). Mỗi test phải FAIL khi mới viết — chạy `mvn -o test -Dtest=...` để xác nhận đỏ trước khi sang task implement.**

- [x] T005 [P] [US1] Integration test backfill `chat-backend/src/test/java/com/example/chat/chat/dm/DmControllerIT.java` — **12/12 xanh**. Dùng `@MockBean CentrifugoClient` (cần `-Dnet.bytebuddy.experimental=true` cho Java 25) thay cho `@TestConfiguration`. Send + History endpoints với async dispatch.
- [x] T006 [P] [US1] Unit test `UserSearchServiceTest.java` — **11/11 xanh**. Escape char đổi sang `!` (xem note dưới).
- [x] T007 [P] [US1] Integration test `UserSearchControllerIT.java` — **14/14 xanh**. Dùng local Postgres (`chat_test` DB) thay Testcontainers (Docker Desktop socket không tương thích).
- [x] T008 [P] [US1] Widget test `chat_frontend/test/features/user_search/user_search_screen_test.dart`. Bao phủ: render ô input + empty state ban đầu; gõ "bo" + chờ debounce → mock API trả 1 kết quả Bob → render "Bob Trần (@bob)"; gõ vào → response cũ về sau response mới: kết quả mới ghi đè (verify seq cancel); kết quả rỗng → render thông báo "Không tìm thấy ai khớp với 'xyz'". Mock `UserRepository` qua `ProviderScope.override`.
- [ ] T009 [P] [US1] **DEFERRED**. Repository test cho `UserRepository.search()` yêu cầu mock `http.Client` — cần thêm `mocktail` dep. Quyết định bỏ qua: (a) backend IT đã verify hành vi URL/auth/response shape, (b) widget test T008 đã verify integration qua Riverpod boundary với fake repo, (c) JSON parse shape kiểm chứng tại runtime trong widget test (any mismatch → cast exception trong `UserSummary.fromJson`).

### Implementation for User Story 1

**Backend — search endpoint:**

- [x] T010 [P] [US1] **Đổi structure**: 2 record tách top-level (`UserSummary.java` + `UserSearchResponse.java`) thay vì nested trong `UserSearchDtos.java` — tránh JPQL parsing issue với nested record constructor.
- [x] T011 [P] [US1] `UserSearchRepository.java` — extends `Repository<UserEntity, String>` (không phải JpaRepository riêng). JPQL `escape '!'` (đổi từ `\` sang `!` để tránh ambiguity Java/JPQL/Postgres escape).
- [x] T012 [US1] `UserSearchService.java` — escape `!`, `%`, `_` (escape `!` trước), validate 1-64, trim, return `UserSearchResponse(echoedQuery, items)`.
- [x] T013 [US1] `UserSearchController.java` — GET `/api/users/search`. Thêm `@ExceptionHandler(MissingServletRequestParameterException.class)` trong `GlobalExceptionHandler` để trả 400 khi thiếu `q` (thay vì 500).

**Backend — backfill DM tests:**

- [x] T014 [US1] **Đổi cách**: Dùng `@MockBean CentrifugoClient` thay vì `@TestConfiguration` — đơn giản hơn, tận dụng được `verify()` của Mockito. Yêu cầu `-Dnet.bytebuddy.experimental=true` trong surefire `argLine`.

**Frontend — user search:**

- [x] T015 [P] [US1] Tạo `chat_frontend/lib/data/models/user_summary.dart` theo [data-model.md > C](./data-model.md).
- [x] T016 [P] [US1] Tạo `chat_frontend/lib/data/user_repository.dart`:
  ```dart
  final userRepositoryProvider = Provider<UserRepository>((ref) =>
      UserRepository(ref.watch(apiClientProvider)));

  class UserRepository {
      final ApiClient _api;
      UserRepository(this._api);

      Future<List<UserSummary>> search(String q) async {
        final encoded = Uri.encodeQueryComponent(q);
        final res = await _api.get('/api/users/search?q=$encoded') as Map<String, dynamic>;
        return (res['items'] as List)
            .cast<Map<String, dynamic>>()
            .map(UserSummary.fromJson)
            .toList();
      }
  }
  ```
- [x] T017 [US1] (Depends T015, T016) Tạo `chat_frontend/lib/features/user_search/user_search_screen.dart`. Cấu trúc: `StatefulConsumerWidget` với `TextEditingController` và `Timer` debounce 300ms; mỗi lần debounce trigger, build query string trim, nếu rỗng → clear list; nếu non-empty → `ref.read(userRepositoryProvider).search(q)` với seq increment, chỉ apply kết quả khi `seq == latestSeq`. Render `ListView` kết quả (mỗi item: `displayName` + `@username` nếu trùng tên), tap → `context.push('/chat/${user.id}')`. Trạng thái rỗng / chưa-gõ / loading / "không tìm thấy" hiển thị rõ.
- [x] T018 [US1] (Depends T017) Sửa `chat_frontend/lib/core/router.dart` thêm route mới:
  ```dart
  GoRoute(
    path: '/search',
    builder: (_, _) => const UserSearchScreen(),
  ),
  ```
- [x] T019 [US1] (Depends T018) Sửa `chat_frontend/lib/features/conversations/conversations_screen.dart` để thêm FAB hoặc app bar action icon `Icons.person_search` → `context.push('/search')`. (Logic list thật còn ở US2 — T026; ở task này chỉ cần button trỏ đúng route.)

**Checkpoint US1**: Phase 3 xong → `/api/users/search` chạy được + UI tìm bạn → mở chat → gửi tin → IT xanh. **MVP có thể demo.**

---

## Phase 4: User Story 2 — Xem & tiếp tục cuộc trò chuyện (Priority: P1)

**Goal**: Sau khi đăng nhập, người dùng thấy danh sách hội thoại của mình sắp xếp theo "hoạt động gần nhất", với trích đoạn tin nhắn cuối. Tap vào item → mở chat của đúng peer.

**Independent Test**: Theo [quickstart.md > 2. Story P1.2](./quickstart.md) — seed 3 hội thoại có thời gian tin cuối khác nhau cho Alice; gọi `GET /api/conversations` thấy 3 item ordering đúng; login Alice trên UI thấy 3 item, tap mở chat đúng peer.

### Tests for User Story 2 ⚠️

- [x] T020 [P] [US2] Integration test `chat-backend/src/test/java/com/example/chat/chat/conversation/ConversationsControllerIT.java`. Cấu trúc `@Nested`: Empty (user mới chưa có cuộc DM → `items: []`), Happy (seed 3 cuộc DM với last_message.created_at khác nhau → order desc đúng; `senderIsMe` đúng dấu; `text` bị cắt khi vượt 200 ký tự), Filter (hội thoại được tạo nhưng chưa có message nào → KHÔNG xuất hiện; hội thoại có message bị soft-deleted hết → KHÔNG xuất hiện), Auth (thiếu token → 401). Bao phủ FR-008 → FR-014.
- [x] T021 [P] [US2] Widget test `chat_frontend/test/features/conversations/conversations_screen_test.dart`. Bao phủ: render empty state khi API trả `items: []` với nút "Tìm bạn"; render list khi có 3 item với đúng tên + trích đoạn + tiền tố "Bạn: " khi `senderIsMe=true`; tap item → verify `GoRouter` push `/chat/<peerId>` đúng; pull-to-refresh → re-fetch (nếu implement).
- [ ] T022 [P] [US2] **DEFERRED** — cùng lý do T009: cần `mocktail`/refactor `ApiClient` để mock được `http.Client`. Widget test T021 phủ shape parse qua fake repo; backend IT T020 verify response shape. Thêm dedicated repo test khi có nhu cầu thứ hai (hoặc khi thêm `mocktail` cho test suite chung).

### Implementation for User Story 2

**Backend — list endpoint:**

- [x] T023 [P] [US2] Tạo `chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationsDtos.java` chứa 4 record: `PeerInfo(id, username, displayName)`, `LastMessagePreview(id, text, ts, senderIsMe)`, `ConversationSummary(conversationId, peer, lastMessage)`, `ConversationsListResponse(items)`. Theo [data-model.md > A](./data-model.md).
- [x] T024 [P] [US2] Tạo `chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationSummaryRepository.java`. Interface với `@Query(value=..., nativeQuery=true)` đúng SQL trong [data-model.md > Q2](./data-model.md). Mapping ra interface projection `ConversationSummaryRow` (cùng file, hoặc file kề bên) với getter camelCase tương ứng `as` alias trong SQL.
- [x] T025 [US2] (Depends T023, T024) Tạo `chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationsService.java`. Method `list(String viewerId)`: gọi repo → map từng `ConversationSummaryRow` sang `ConversationSummary` với `senderIsMe = row.getLastMessageSenderId().equals(viewerId)`; trả `ConversationsListResponse(items)`. Constructor injection.
- [x] T026 [US2] (Depends T025) Tạo `chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationsController.java`:
  ```java
  @GetMapping("/api/conversations")
  public ConversationsDtos.ConversationsListResponse list(
      @RequestAttribute(AuthFilter.USER_ID_ATTR) String viewerId);
  ```

**Frontend — conversations list:**

- [x] T027 [P] [US2] Tạo `chat_frontend/lib/data/models/conversation_summary.dart` (chứa cả class `LastMessagePreview` ở dưới cùng file) theo [data-model.md > C](./data-model.md).
- [x] T028 [P] [US2] Sửa `chat_frontend/lib/data/chat_repository.dart` thêm method:
  ```dart
  Future<List<ConversationSummary>> listConversations() async {
    final res = await _api.get('/api/conversations') as Map<String, dynamic>;
    return (res['items'] as List)
        .cast<Map<String, dynamic>>()
        .map(ConversationSummary.fromJson)
        .toList();
  }
  ```
  Thêm `final conversationsProvider = FutureProvider.autoDispose<List<ConversationSummary>>((ref) async => ref.watch(chatRepositoryProvider).listConversations());` ở file cùng tên hoặc `features/conversations/conversations_screen.dart`.
- [x] T029 [US2] (Depends T019, T027, T028) Sửa `chat_frontend/lib/features/conversations/conversations_screen.dart`. Thay nội dung mock (nếu có) bằng `ref.watch(conversationsProvider)`:
  - `loading` → spinner;
  - `error` → SnackBar + thông điệp friendly;
  - `data` rỗng → empty state ("Chưa có cuộc trò chuyện — Tìm bạn để bắt đầu") + nút "Tìm bạn" (đã có FAB từ T019);
  - `data` có item → `ListView.builder` mỗi item hiển thị `peer.displayName` (kèm `@username` nếu cần phân biệt — đơn giản: luôn hiển thị `@username` ở dòng thứ 2), trích đoạn `lastMessage.text` với prefix `'Bạn: '` khi `senderIsMe`, thời gian relative (vd "5 phút trước") — dùng helper nhỏ format `ts`. Tap → `context.push('/chat/${item.peer.id}').then((_) => ref.invalidate(conversationsProvider))` để cập nhật khi quay lại.
- [x] T030 [US2] (Depends T029) Verify `chat_frontend/lib/core/router.dart` đảm bảo route mặc định sau login là `/conversations`; nếu chưa, sửa redirect ở Splash/Login để landing đến `/conversations`.

**Checkpoint US2**: Phase 4 xong → cả 2 P1 story chạy độc lập. Người dùng có thể login → thấy list → mở chat → quay lại thấy item mới ở top.

---

## Phase 5: Polish & Cross-Cutting Concerns

**Purpose**: Tài liệu, smoke test cuối, commit hoàn chỉnh.

- [x] T031 [P] Cập nhật `docs-app-chat/api.md` thêm 2 section mới: "Conversations" và "User Search" với method/path/auth/request/response/error theo cùng style các section auth hiện hữu (xem 001-user-auth/contracts làm ví dụ). Tham chiếu OpenAPI ở `specs/002-dm-conversations-ux/contracts/dm-discovery-api.yaml`.
- [x] T032 [P] Cập nhật `docs-app-chat/roadmap.md`:
  - Trong bảng "Tổng quan các giai đoạn", đổi trạng thái GĐ 2 thành "Đang triển khai — đã có persist Postgres, còn upload file/MinIO".
  - Trong "Giai đoạn 1 — Backend", thêm 2 dòng:
    - `- [x] Endpoint GET /api/users/search → tìm user theo prefix(username) / substring(displayName)`
    - `- [x] Endpoint GET /api/conversations → list DM gần đây của user hiện tại với last message preview`
  - Trong "Giai đoạn 1 — Frontend", thêm `- [x] Màn Tìm bạn (/search) + ConversationsScreen dùng API thật`.
- [x] T033 **Backend 73/73 xanh** (AppJwtServiceTest 5, AuthControllerIT 14, AuthEnforcementFilterTest 7, AuthServiceTest 5, ConversationsControllerIT 8, DmControllerIT 12, UserSearchControllerIT 14, UserSearchServiceTest 11) — `mvn -o test`. **Frontend 27/27 xanh** (auth login 4, auth register 2, AuthStorage 11, router 3, conversations_screen 5, user_search_screen 6, widget_test 1) — `flutter test`. Tất cả 100/100 test xanh.
- [ ] T034 Thực thi [quickstart.md mục 1a/1b/2b/2c](./quickstart.md) thủ công trên local; verify mọi edge case trong 1c/2d. Tick "Definition of Done" trong quickstart.md.
- [ ] T035 Tạo các commit theo Conventional Commits (xem "Implementation Strategy" bên dưới). Push branch `002-dm-conversations-ux` lên remote (nếu áp dụng) và tạo PR với mô tả tham chiếu [spec.md](./spec.md) + [plan.md](./plan.md).

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: Không phụ thuộc; chạy đầu tiên.
- **Foundational (Phase 2)**: Phụ thuộc Setup. Phải xong trước US2 (vì T024 native query LATERAL JOIN cần index để perf đúng). US1 có thể bắt đầu song song mà không chờ T003/T004 — chỉ cần chờ Setup.
- **US1 (Phase 3)**: Bắt đầu sau Setup. Có thể chạy song song với Phase 2 ở mức task BE/FE không liên quan đến `messages` index.
- **US2 (Phase 4)**: Bắt đầu sau Phase 2.
- **Polish (Phase 5)**: Sau khi cả US1 + US2 xong.

### Story-level Dependencies

- US1 và US2 **độc lập** về mặt logic — không chia sẻ file backend nào. Frontend có 1 điểm giao: `conversations_screen.dart` cần FAB từ US1 (T019) và list logic từ US2 (T029). T029 phụ thuộc T019.

### Within Each User Story

- **Test-First**: T005–T009 (tests US1) và T020–T022 (tests US2) viết & FAIL trước khi sang task implement tương ứng.
- **Models trước Service trước Controller**: T010/T011 trước T012 trước T013; T023/T024 trước T025 trước T026.
- **Backend service trước frontend repository** (vì repo cần biết shape JSON): T013 trước T016; T026 trước T028.

### Parallel Opportunities

- T005, T006, T007, T008, T009 cùng song song (5 file test khác nhau).
- T010, T011 song song (2 file BE khác nhau).
- T015, T016 song song (2 file FE khác nhau).
- T020, T021, T022 song song.
- T023, T024 song song.
- T027, T028 song song.
- T031, T032 song song.

---

## Parallel Example: User Story 1

```bash
# Đợt 1 — Tests (chạy song song, sẽ FAIL):
Task: "T005 [US1] Tạo DmControllerIT.java"
Task: "T006 [US1] Tạo UserSearchServiceTest.java"
Task: "T007 [US1] Tạo UserSearchControllerIT.java"
Task: "T008 [US1] Tạo user_search_screen_test.dart"
Task: "T009 [US1] Tạo user_repository_test.dart"

# Đợt 2 — Backend skeleton (sau khi đợt 1 viết xong):
Task: "T010 [US1] Tạo UserSearchDtos.java"
Task: "T011 [US1] Tạo UserSearchRepository.java"

# Đợt 3 — Lắp service rồi controller (sequential trong cùng đợt):
T012 → T013

# Đợt 4 — Frontend models + repo (song song):
Task: "T015 [US1] Tạo user_summary.dart"
Task: "T016 [US1] Tạo user_repository.dart"

# Đợt 5 — UI + router (sequential):
T017 → T018 → T019
```

---

## Implementation Strategy

### MVP First (US1)

1. Phase 1 (Setup) → 2 task.
2. Phase 2 (Foundational) → verify index; thêm migration nếu cần.
3. Phase 3 (US1) → viết tests RED → implement → tests GREEN.
4. **STOP & VALIDATE**: Chạy mục 1a/1b của quickstart. Nếu xanh, có thể commit & demo MVP "tìm bạn → gửi tin đầu".

### Incremental Delivery

1. Setup + Foundational → 1 commit nhỏ (`chore(db): add idx_messages_conversation_created` nếu T004 áp dụng).
2. US1 backend (T005–T014) → commit `feat(user-search): GET /api/users/search + IT` và `test(dm): backfill DmControllerIT`.
3. US1 frontend (T015–T019) → commit `feat(user-search): màn UserSearchScreen + route /search`.
4. US2 backend (T020, T023–T026) → commit `feat(conversations): GET /api/conversations với LATERAL JOIN + IT`.
5. US2 frontend (T021, T022, T027–T030) → commit `feat(conversations): list thật từ API + empty state + navigate`.
6. Polish (T031–T035) → commit `docs(api): user-search & conversations` và `docs(roadmap): tick GĐ 2 + endpoint mới`.

### Parallel Team (nếu nhiều người)

- Dev A: Phase 1 + Phase 2 + US1 backend (T005–T014).
- Dev B (sau T002): US1 frontend (T015–T019).
- Dev C (sau T004): US2 backend (T020, T023–T026).
- Dev D (sau T026 dùng response thật để mock FE): US2 frontend (T021, T022, T027–T030).

---

## Notes

- Mọi test backend phải tuân thủ quy ước CLAUDE.md: `@Nested` + `@DisplayName` tiếng Việt mô tả hành vi nghiệp vụ, tên method `should<Behavior>_when<Condition>`, AAA structure.
- Index DB (T003/T004): cập nhật kết quả ở đây sau khi thực hiện —
  - [ ] T003 kết quả: ___________________________ (PASTE output `\d+ messages` ngắn gọn, hoặc "đã có" / "thiếu").
  - [ ] T004 trạng thái: ___________________________ (skipped / applied + commit hash).
- KHÔNG commit cùng commit với các file dirty từ bug fix HMAC + history Postgres (T001 đã xử lý chúng).
- Pattern `ApiException` + `ApiError` JSON envelope đã có sẵn ở `chat-backend/src/main/java/com/example/chat/common/`. Mọi 4xx mới phải dùng cùng pattern này (không trả response shape khác).
- Trước khi đẩy `feat/...` commit: chạy `dart format chat_frontend/` để tránh diff format ngoài chủ ý.
