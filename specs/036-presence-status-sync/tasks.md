---
description: "Task list — Trạng thái hoạt động đồng nhất trên mọi thiết bị"
---

# Tasks: Trạng thái hoạt động đồng nhất trên mọi thiết bị

**Input**: Design documents from `/specs/036-presence-status-sync/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/presence-api.yaml](contracts/presence-api.yaml)

**Tests**: BẮT BUỘC theo Constitution Nguyên tắc VI — endpoint công khai phải có integration test (happy path + error path); `@DisplayName` tiếng Việt, `@Nested` theo nhóm hành vi, tên method `should<Behavior>_when<Condition>`, trace `// FR-xxx`.

**Organization**: gom theo user story để mỗi lát tự kiểm chứng và tự giao được.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: chạy song song được (khác file, không phụ thuộc task chưa xong)
- **[Story]**: US1 / US2 / US3 / US4 theo spec.md

**Ghi chú về thứ tự phase**: US4 (riêng tư, P3) được đặt **ngay sau US1** thay vì theo đúng thứ tự ưu tiên. Lý do: nó là một phần của giao kèo dữ liệu endpoint — vá sau sẽ phải đổi hình dạng phản hồi mà frontend đã dựng theo.

---

## Phase 1: Setup

**Purpose**: dựng khung cấu hình, chưa có hành vi.

- [X] T001 Tạo package `chat-backend/src/main/java/com/example/chat/presence/` và package test tương ứng `chat-backend/src/test/java/com/example/chat/presence/`
- [X] T002 Thêm nhóm `Presence` vào `chat-backend/src/main/java/com/example/chat/config/AppProperties.java`: `scanIntervalMs` (20000), `onlineWindowSeconds` (60), `retentionDays` (30), `maxBatchSize` (200), `peerCacheTtlSeconds` (60). Thêm vào constructor chuẩn + một overload giữ tương thích như các nhóm `gif`/`myDocuments` đang làm, kèm `defaultPresence()`
- [X] T003 Khai báo khối `app.presence` trong `chat-backend/src/main/resources/application.yml`, mọi giá trị đọc từ biến môi trường có mặc định (`${APP_PRESENCE_SCAN_INTERVAL_MS:20000}`…)

---

## Phase 2: Foundational (chặn mọi user story)

**Purpose**: hạ tầng bắt buộc phải xong trước khi bất kỳ story nào chạy được.

**⚠️ Không story nào bắt đầu được trước khi phase này xong.**

- [X] T004 Thêm `Mono<Map> channels(String pattern)` vào `chat-backend/src/main/java/com/example/chat/centrifugo/CentrifugoClient.java` — `POST /api/channels` body `{"pattern": ...}`, dùng lại đúng khuôn của method `presence(...)` hiện có: kiểm `error` trong phản hồi, `Retry.backoff(3, 100ms)`, `CircuitBreakerOperator`, `doOnError` không log nội dung nhạy cảm
- [X] T005 [P] Thêm `Mono<Set<String>> onlineUserIds()` vào `CentrifugoClient` — gọi `channels("system:*")`, trích `userId` từ tên kênh `system:<userId>`, bỏ qua tên kênh dị dạng. Hằng `SYSTEM_CHANNEL_PREFIX` có tên, không magic string
- [X] T006 [P] Viết `chat-backend/src/main/java/com/example/chat/presence/UserPresenceRegistry.java` — `ConcurrentHashMap<String, Instant>` với `markOnline(Set<String>, Instant)`, `lastActiveAt(String)`, `evictOlderThan(Instant)`. Bất biến: mốc chỉ tiến về phía trước, `markOnline` không bao giờ xoá ai vắng mặt (FR-026)
- [X] T007 Viết `chat-backend/src/main/java/com/example/chat/presence/PresenceTaskSchedulerConfig.java` — bean `ThreadPoolTaskScheduler` **riêng** cho presence (`poolSize=1`, tiền tố tên luồng `presence-scan-`). **Bắt buộc**: `@EnableScheduling` mặc định dùng scheduler MỘT luồng dùng chung với `BackgroundTaskScheduler` (5s), `AppointmentScheduler` (30s), `CallRingTimeoutJob` — dùng chung sẽ làm chậm đường đẩy thông báo (PERF-01, FR-024)
- [X] T008 [P] Viết `chat-backend/src/test/java/com/example/chat/presence/UserPresenceRegistryTest.java` — `@Nested`: "Ghi nhận online" (ghi đè mốc / không xoá người vắng mặt / mốc chỉ tiến tới), "Dọn mục cũ" (xoá đúng ngưỡng / giữ mục trong ngưỡng). Trace `// FR-026`

**Checkpoint**: registry và lời gọi Centrifugo đã dùng được độc lập.

---

## Phase 3: US1 — Nhìn đâu cũng thấy giống nhau (P1) 🎯 MVP

**Goal**: người đang mở ứng dụng được hiển thị giống nhau trên điện thoại, máy tính và web.

**Independent Test**: mở tài khoản A trên một máy; xem A từ tài khoản B trên ba nền tảng — cả ba đều hiện đang hoạt động trong vòng 20 giây (quickstart kịch bản 1, 2).

### Backend — nguồn chân lý

- [X] T009 [US1] Viết `chat-backend/src/main/java/com/example/chat/presence/PresenceScanScheduler.java` — `@Scheduled(fixedDelayString = "${app.presence.scan-interval-ms}")` gắn với scheduler riêng ở T007; gọi `centrifugoClient.onlineUserIds()`, `block()` **bên trong luồng riêng này** (vô hại vì không phải luồng dùng chung), `registry.markOnline(...)`, rồi `registry.evictOlderThan(...)`. Quét lỗi → log warn và **giữ nguyên dữ liệu cũ**, không xoá gì (FR-026)
- [X] T010 [P] [US1] Viết `chat-backend/src/main/java/com/example/chat/presence/PresenceDtos.java` — `record UserPresenceDto(String userId, boolean online, Instant lastActiveAt)` và `record PresenceListResponse(List<UserPresenceDto> items, Instant serverTime)`, khớp [contracts/presence-api.yaml](contracts/presence-api.yaml)
- [X] T011 [US1] Viết `chat-backend/src/main/java/com/example/chat/presence/PresenceService.java` — `presenceFor(String viewerId, List<String> userIds)`: khử trùng id, suy `online` theo `now - lastActiveAt ≤ onlineWindow`, trả `lastActiveAt`. Không biết HTTP, không trả `ResponseEntity`
- [X] T012 [US1] Kiểm tra bất biến lúc khởi động trong `PresenceService` hoặc config: `onlineWindowSeconds * 1000 ≥ 2 * scanIntervalMs`, sai thì ném lỗi dừng ứng dụng. Nếu không, một lần quét trượt sẽ đẩy người đang online thành đã rời (research.md R7)
- [X] T013 [US1] Viết `chat-backend/src/main/java/com/example/chat/presence/PresenceController.java` — `GET /api/presence`, nhận `@RequestParam("userIds") String userIdsCsv` và `@RequestAttribute(AuthFilter.USER_ID_ATTR) String viewerId`, `viewerId == null` → `ApiException.unauthorized`. Vượt `maxBatchSize` → `ApiException` 400 `VALIDATION_FAILED`. Chỉ gọi service, không chạm repository
- [X] T014 [P] [US1] Viết `chat-backend/src/test/java/com/example/chat/presence/PresenceServiceTest.java` — `@Nested`: "Suy trạng thái đang hoạt động" (trong khoảng ân hạn → online / ngoài khoảng → offline kèm mốc / chưa từng ghi nhận → offline + mốc null). Trace `// FR-007`, `// FR-009`
- [X] T015 [P] [US1] Viết test trích userId từ tên kênh trong `chat-backend/src/test/java/com/example/chat/presence/PresenceScanSchedulerTest.java` — `system:u_01K8A` → `u_01K8A`; bỏ qua `chat:dm:...`, `system:`, chuỗi rỗng. Trace `// FR-003`

### Frontend — đổi nguồn dữ liệu

- [X] T016 [P] [US1] Viết `chat_frontend/lib/data/models/user_presence.dart` — `UserPresence { bool online, DateTime? lastActiveAt }` với `fromJson`, `==`/`hashCode` (Riverpod `select()` cần so sánh giá trị để không rebuild thừa)
- [X] T017 [US1] Viết `chat_frontend/lib/data/presence_repository.dart` — `fetchPresence(List<String> userIds)` gọi `GET /api/presence?userIds=...` qua `api_client.dart` (đã gắn `Authorization: Bearer`). Trả `(Map<String, UserPresence>, DateTime serverTime)`. Chia lô nếu vượt giới hạn
- [X] T018 [US1] Viết lại `chat_frontend/lib/features/chat/state/user_presence_state.dart`: state `Map<String, UserPresence>`; sổ đếm tham chiếu `_watchCountByUserId`; **đúng một** `Timer.periodic` (FR-011); `watch(userId)` / `unwatch(userId)`; tập rỗng → dừng timer; hỏi ngay khi có người xem đầu tiên; yêu cầu lỗi → giữ nguyên state (FR-017); `dispose` huỷ timer. **Lưu `_serverTimeOffset = serverTime - DateTime.now()` sau mỗi lần hỏi** và phơi ra cho lớp hiển thị — FR-010 đòi diễn giải mốc theo giờ máy chủ; kẹp khoảng âm ở T031 chỉ chữa triệu chứng, máy chạy nhanh 10 phút vẫn sẽ hiện "Truy cập 10 phút trước" cho người đang online
- [X] T019 [US1] Thêm extension `isOnline(String userId)` trên `Map<String, UserPresence>` trong cùng file, để 6 nơi tiêu thụ giữ nguyên dạng `ref.watch(userPresenceProvider.select(...))` — `select()` là thứ chặn cả danh sách rebuild theo mỗi thay đổi (chú thích cố ý tại `conversation_tile.dart:185`)
- [X] T020 [US1] Gỡ suy diễn sai trong `chat_frontend/lib/features/chat/global_chat_listener.dart`: **xoá** nhánh `ChatLeaveEvent → setOnline(false)` (~dòng 792-795, FR-014); **xoá** lời gọi `updatePresenceList` trong `ChatSubscriptionRecoveredEvent` (~dòng 1031-1039, FR-004 cũ chỉ ghi true); giữ `ChatJoinEvent` làm gợi ý lạc quan (FR-015)
- [X] T021 [P] [US1] Dọn `chat_frontend/lib/services/centrifugo_service.dart`: gỡ `getPresenceUserIds` (dòng ~1222) nếu sau T020 không còn ai gọi. **Giữ nguyên `joinLeave: true`** ở `_subscriptionConfig` (~dòng 1057) vì T020 vẫn cần `ChatJoinEvent` làm gợi ý lạc quan (FR-015)
- [X] T022 [US1] Cập nhật 6 nơi tiêu thụ sang extension mới: `chat_frontend/lib/features/chat/widgets/conversation_tile.dart:180`, `chat_frontend/lib/features/chat/chat_screen.dart:3617`, `chat_frontend/lib/features/chat/info/conversation_info_panel.dart:411`, `chat_frontend/lib/features/chat/room/widgets/room_members_list_view.dart`, `room_leaders_view.dart`, `room_deputies_dialog.dart`
- [X] T023 [US1] Nối `watch`/`unwatch` tại MỘT chỗ: `global_chat_listener.dart` đồng bộ tập theo dõi theo danh sách hội thoại. **Đổi so với kế hoạch**: ban đầu định đăng ký trong `initState` của từng màn, nhưng widget khởi động timer định kỳ làm mọi widget test dựng nó báo `Pending timers`. Đặt trong provider realtime thì test nào không cần realtime sẽ không dựng tới
- [X] T024 [P] [US1] Viết `chat_frontend/test/data/presence_repository_test.dart` — parse phản hồi, `lastActiveAt` null, chia lô khi vượt giới hạn. Mock bằng `mocktail`
- [X] T025 [P] [US1] Viết `chat_frontend/test/features/chat/state/user_presence_state_test.dart` — "Một timer duy nhất" (N người xem → 1 yêu cầu mỗi chu kỳ, SC-006), "Đếm tham chiếu" (widget cuối rời mới ngừng theo dõi), "Lỗi mạng" (giữ nguyên state, FR-017), "Đổi tài khoản" (xoá sạch, FR-016)
- [X] T026 [US1] Viết `chat-backend/src/test/java/com/example/chat/presence/PresenceControllerIT.java` — `@Nested "GET /api/presence"`: "Token hợp lệ + danh sách id → 200 kèm trạng thái", "Thiếu Authorization header → 401", "Vượt số id tối đa → 400 VALIDATION_FAILED", "userIds rỗng → 400". Trace `// FR-002`

**Checkpoint**: chấm xanh đã đúng và đồng nhất trên mọi nền tảng — **đây là lời phàn nàn gốc đã được giải quyết**. Chạy quickstart kịch bản 1, 2, 5.

---

## Phase 4: US4 — Không dò được trạng thái người lạ (P3, đặt sớm vì thuộc giao kèo)

**Goal**: chỉ người có quan hệ trò chuyện mới thấy trạng thái của nhau.

**Independent Test**: hỏi `/api/presence` với id một người hoàn toàn không quen → trả về giống hệt người chưa từng hoạt động (quickstart kịch bản 7).

- [X] T027 [US4] Viết `chat-backend/src/main/java/com/example/chat/presence/ConversationPeerCache.java` — bọc `ConversationMemberRepository.findPeerUserIds(userId)` (đã có sẵn từ Feature 015) bằng nhớ tạm trong tiến trình, sống `peerCacheTtlSeconds` (mặc định 60s). Không nhớ tạm thì 200 người online = 10 truy vấn/giây thường trực chỉ để kiểm quyền (research.md R3)
- [X] T028 [US4] Nối lọc quan hệ vào `PresenceService.presenceFor` — id không thuộc tập quan hệ trả `{online: false, lastActiveAt: null}`, **giống khít** người chưa từng hoạt động. Không 403, không mã lỗi riêng, không trường nào phân biệt được (FR-022)
- [X] T029 [P] [US4] Bổ sung `@Nested "Lọc riêng tư"` vào `PresenceServiceTest.java` — "Người có DM chung → trả trạng thái thật", "Người cùng nhóm → trả trạng thái thật", "Người không quan hệ → trả như chưa từng hoạt động", "Người không quan hệ ĐANG online → vẫn trả offline". Trace `// FR-021`, `// FR-022`
- [X] T030 [P] [US4] Bổ sung `@Nested "Riêng tư"` vào `PresenceControllerIT.java` — hỏi id người lạ qua HTTP thật, khẳng định phản hồi không phân biệt được với người chưa hoạt động. Trace `// SC-010`

**Checkpoint**: giao kèo dữ liệu đã chốt, frontend dựng lên trên được mà không sợ đổi.

---

## Phase 5: US2 — Biết người ta rời đi bao lâu rồi (P2)

**Goal**: hiện "Truy cập 5 phút trước" kiểu Zalo.

**Independent Test**: một tài khoản đóng hẳn ứng dụng, chờ 5 phút, kiểm tra dòng chữ đúng và giống nhau trên mọi máy đang xem (quickstart kịch bản 4).

- [X] T031 [P] [US2] Viết `chat_frontend/lib/features/chat/state/presence_text.dart` — hàm thuần nhận `UserPresence` + `AppLocalizations` + `DateTime now` (đã bù `_serverTimeOffset` từ T018), trả chuỗi theo bậc: online → "Đang hoạt động"; mốc null → "Không hoạt động"; khoảng **âm** → "Đang hoạt động" (đồng hồ thiết bị lệch, FR-010); < 60 phút → phút; < 24 giờ → giờ; còn lại → ngày. Đặt cạnh state presence, **không** tạo `utils.dart` chung (Nguyên tắc II)
- [X] T032 [P] [US2] Thêm chuỗi vào `chat_frontend/lib/l10n/app_vi.arb` và `chat_frontend/lib/l10n/app_en.arb`: `lastSeenMinutesAgo`, `lastSeenHoursAgo`, `lastSeenDaysAgo` dạng plural, đặt cạnh `active`/`inactive` (dòng 436-437). Chạy sinh lại l10n
- [X] T033 [US2] Sửa `_presenceText` trong `chat_frontend/lib/features/chat/chat_screen.dart` (~dòng 3602) dùng `presence_text.dart`. Giữ nguyên nhánh `_isRoom` trả số thành viên (FR-020) và các nhánh trạng thái kết nối Centrifugo
- [X] T034 [US2] Hiện mốc truy cập trong `chat_frontend/lib/features/chat/info/conversation_info_panel.dart` (~dòng 411) — cùng một hàm định dạng, không nhân bản luật
- [X] T035 [P] [US2] Viết `chat_frontend/test/features/chat/state/presence_text_test.dart` — mỗi bậc thời gian một test, cộng biên (59s/60s, 59 phút/60 phút, 23 giờ/24 giờ), cộng khoảng âm, cộng mốc null. Trace `// FR-008`, `// FR-010`

**Checkpoint**: quickstart kịch bản 4 chạy được.

---

## Phase 6: US3 — Bấm home rồi quay lại không bị coi là đã rời đi (P2)

**Goal**: khoảng ân hạn hoạt động đúng; không nhấp nháy khi dùng bình thường.

**Independent Test**: bấm home 30 giây rồi quay lại, máy thứ hai không thấy trạng thái đổi (quickstart kịch bản 3).

- [X] T036 [US3] Nối vòng đời ứng dụng vào `user_presence_state.dart` bằng `AppLifecycleListener` — xuống nền dừng timer (FR-016), lên tiền cảnh hỏi ngay rồi khởi động lại timer (FR-013). Huỷ listener trong `dispose`
- [X] T037 [P] [US3] Bổ sung `@Nested "Vòng đời ứng dụng"` vào `user_presence_state_test.dart` — "Xuống nền → không còn yêu cầu nào phát ra", "Lên tiền cảnh → hỏi ngay, không chờ hết chu kỳ". Trace `// FR-013`, `// FR-016`
- [X] T038 [P] [US3] Bổ sung `@Nested "Khoảng ân hạn"` vào `PresenceServiceTest.java` — người vắng mặt ở đúng **một** lần quét vẫn còn online; vắng quá khoảng ân hạn mới thành offline. Trace `// FR-007`, `// SC-004`

**Checkpoint**: cả 4 user story xong.

---

## Phase 7: Hoàn thiện & việc cắt ngang

- [X] T039 [P] Chạy `dart format .` trong `chat_frontend/` (Nguyên tắc I bắt buộc trước commit)
- [X] T040 [P] Thêm mục `GET /api/presence` vào `docs-app-chat/api.md` — tham số, phản hồi, quy tắc riêng tư, và ghi rõ hai trường hợp cố ý không phân biệt được
- [X] T041 [P] Ghi vào `docs-app-chat/dev-guide.md` biến môi trường `APP_PRESENCE_*` và bất biến "khoảng ân hạn ≥ 2 × chu kỳ quét"
- [X] T042 [P] Ghi vào `docs-app-chat/architecture.md` một ADR ngắn: vì sao mốc hoạt động giữ trong bộ nhớ chứ không dùng Redis, và ràng buộc "chỉ đúng khi backend chạy một tiến trình"
- [X] T043 Kiểm tra test perf cũ `chat_frontend/test/perf/presence_rebuild_test.dart` và `chat_screen_rebuild_benchmark_test.dart` còn xanh — chúng canh đúng việc `select()` không bị bỏ khi đổi kiểu state
- [X] T044 Chạy `make backend-test` và `cd chat_frontend && flutter test`. **So với baseline, không so với số 0**: frontend có sẵn ~77 test đỏ trên `main` (license/poll/board/typing/sticker renderSize); backend dùng chung DB test, lần chạy bị kill làm lần sau đỏ giả ở khoá ngoại `conversations_created_by`
- [ ] T045a Kiểm chứng SC-008: gửi tin nhắn và nhận thông báo đẩy **trong lúc** scheduler đang quét, xác nhận không khựng. T007 chỉ phòng ngừa nguyên nhân, chưa chứng minh kết quả
- [ ] T045 Chạy đủ 10 kịch bản kiểm tay trong [quickstart.md](quickstart.md) — đặc biệt kịch bản 2 (đóng một thiết bị) và 6 (tắt Centrifugo), là hai thứ test tự động không bắt được

---

## Dependencies

```
Phase 1 (Setup) → Phase 2 (Foundational) → Phase 3 (US1) → Phase 4 (US4) → Phase 5 (US2) → Phase 6 (US3) → Phase 7
                                                  ↑
                                          MVP dừng được ở đây
```

**Phụ thuộc trong từng story**:
- T004 → T005 (trích id cần lời gọi channels trước)
- T006, T007 → T009 (scheduler cần registry và scheduler bean)
- T009, T011 → T013 (controller cần service)
- T010 → T011, T013 (DTO trước service và controller)
- T016 → T017 → T018 → T019 → T022, T023
- T027 → T028 (cache trước khi nối vào service)
- T031, T032 → T033, T034
- T018 → T036 (vòng đời gắn vào notifier đã viết lại)

**Chạy song song được**: các task đánh `[P]` trong cùng phase — chúng ở file khác nhau và không phụ thuộc nhau. Ví dụ T005/T006/T008 sau khi T004 xong; T024/T025 song song với T026; T029/T030 song song.

**Cắt backend ↔ frontend**: T009-T015 (backend US1) và T016-T019 (frontend US1) làm song song được sau khi T010 chốt hình dạng DTO.

---

## Implementation Strategy

**MVP = Phase 1 + 2 + 3 + 4** (T001-T030). Hết Phase 4 là:
- Chấm xanh đúng và đồng nhất trên mọi thiết bị — đúng thứ người dùng báo lỗi
- Giao kèo dữ liệu đã chốt, không phải đổi về sau
- Đóng một thiết bị không còn làm người dùng bị coi là đã rời đi

Phase 5 và 6 thêm phần "Truy cập X phút trước" và khoảng ân hạn — giá trị thật nhưng không phải điều kiện để sửa được lỗi gốc.

**Tổng: 46 task** — US1: 18 · US4: 4 · US2: 5 · US3: 3 · Setup/Foundational: 8 · Hoàn thiện: 8
