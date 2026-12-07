---

description: "Task list for feature 025 — Ghim tin nhắn trong nhóm"
---

# Tasks: Ghim tin nhắn trong nhóm

**Input**: Design documents from `/specs/025-room-message-pin/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/room-pin-api.yaml](contracts/room-pin-api.yaml), [quickstart.md](quickstart.md)

**Tests**: Theo Constitution (Nguyên tắc VI), endpoint công khai PHẢI có integration test (happy path + 1 error path). Feature này chạm 2 boundary HTTP (`PUT /api/chat/messages/{id}/pin` mở cho nhóm, `GET /api/rooms/{roomId}/pins` mới) nên test là **bắt buộc**, không tuỳ chọn.

**Organization**: Tasks nhóm theo user story để mỗi story hoàn thành và kiểm thử độc lập được.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: chạy song song được (khác file, không phụ thuộc task chưa xong)
- **[Story]**: US1 / US2 / US3 theo spec.md
- Mọi task ghi rõ đường dẫn file

## Path Conventions

- Backend: `chat-backend/src/main/java/com/example/chat/...`, test ở `chat-backend/src/test/java/com/example/chat/...`
- Frontend: `chat_frontend/lib/...`, test ở `chat_frontend/test/...`

---

## Phase 1: Setup

**Purpose**: Lấy mốc hồi quy trước khi đụng vào code dùng chung với DM. Không có bước khởi tạo project nào — feature này chạy trên codebase sẵn có.

- [X] T001 ~~Lấy mốc baseline `PinControllerIT` TRƯỚC khi sửa~~ — **không thực hiện được như dự định**: Docker daemon tắt tại thời điểm đó nên Testcontainers không chạy, mọi test đều error khi load ApplicationContext. Thay bằng đối chiếu sau khi sửa: **13 test DM cũ (SetPin 7 + AuthAndPermissions 3 + ListPins 3) còn nguyên vẹn và đều xanh** → SC-007 vẫn được chứng minh, chỉ là bằng cách khác
- [X] T002 [P] Mốc frontend: **382 pass / 12 fail**. 12 fail có SẴN TRƯỚC feature này, do lỗi compile lan ra từ refactor `bubbleGlobalRect` → `anchor: BubbleAnchor` chưa commit trong working tree — không liên quan feature 025

**Checkpoint**: Có mốc baseline để chứng minh không hồi quy ở cuối feature.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: DTO và phụ thuộc mà cả ba user story đều cần.

**⚠️ CRITICAL**: Không story nào bắt đầu được trước khi phase này xong.

- [X] T003 [P] Thêm `record RoomPinsResponse(List<PinnedItem> items, List<PinEventDto> events)` vào `chat-backend/src/main/java/com/example/chat/chat/pin/PinDtos.java` theo schema trong [contracts/room-pin-api.yaml](contracts/room-pin-api.yaml)
- [X] T004 Thêm `RoomAccessGuard` và `MessageService` vào constructor của `chat-backend/src/main/java/com/example/chat/chat/pin/PinService.java` (chỉ tiêm phụ thuộc, chưa đổi hành vi — giữ build xanh)
- [X] T005 Khai báo hằng số có tên cho trần số tin ghim trả về (50 — FR-008a) trong `chat-backend/src/main/java/com/example/chat/chat/pin/PinService.java`. Không để số trần rải trong thân hàm (Nguyên tắc I). Ngưỡng rate limit là hằng số riêng đặt ở `PinController` — thuộc T029, không làm ở đây

**Checkpoint**: Build backend xanh, chưa đổi hành vi nào.

---

## Phase 3: User Story 1 — Ghim tin quan trọng để cả nhóm nhìn thấy (Priority: P1) 🎯 MVP

**Goal**: Ghim/bỏ ghim được trong nhóm, banner ghim hiện ở đầu khung chat, mọi thành viên đều thao tác được.

**Independent Test**: Mở một nhóm, ghim một tin → không lỗi, banner hiện. Bỏ ghim → banner mất. Không cần thiết bị thứ hai.

### Tests for User Story 1 ⚠️ VIẾT TRƯỚC, phải FAIL trước khi implement

Tất cả nằm trong `@Nested` mới "Ghim tin nhắn trong nhóm" của `chat-backend/src/test/java/com/example/chat/chat/pin/PinControllerIT.java`. Mỗi test có `@DisplayName` tiếng Việt + comment trace `// FR-xxx` (Nguyên tắc VI).

- [X] T006 [P] [US1] Test `pinMessage_inRoomAsMember_returns200` — thành viên ghim tin trong nhóm → 200 + `pinned=true` (FR-001)
- [X] T007 [P] [US1] Test `unpinMessage_byDifferentMember_returns200` — B bỏ ghim tin do A ghim → 200; ghim là tài sản chung của nhóm (FR-002, FR-003)
- [X] T008 [P] [US1] Test `pinMessage_asNonMember_returns404` — người ngoài nhóm ghim → **404** (FR-004, SC-005). Cố ý dùng 404 chứ không phải 403: `ensureMember` của endpoint toggle đã luôn trả 404 để không lộ tin có tồn tại hay không, đổi sang 403 sẽ vừa hồi quy DM vừa tạo kênh dò tin. Endpoint list nhóm mới thì dùng 403 `NOT_A_MEMBER` theo `RoomAccessGuard` (T010)
- [X] T009 [P] [US1] Test `pinMessage_alreadyPinned_isIdempotent` — ghim lại tin đã ghim → không thêm dòng `message_pins`, không thêm dòng `message_pin_events` (FR-005, SC-006)
- [X] T010 [P] [US1] Test `listRoomPins_asNonMember_returns403` — người ngoài nhóm gọi `GET /api/rooms/{roomId}/pins` → 403 (FR-009, SC-005)
- [X] T011 [P] [US1] Test `listRoomPins_returnsItemsOrderedByPinnedAtDesc` — danh sách ghim sắp xếp ghim mới nhất trước (FR-008)
- [X] T011a [P] [US1] Test `pinMessage_inRoom_publishesEventToRoomChannel` — sự kiện pin được ghi vào outbox trên kênh `chat:room:{conversationId}`, KHÔNG phải kênh DM (FR-011). Đây là lưới an toàn cho chính dòng lệnh gỡ chặn ở T012: resolve nhầm kênh thì mọi test khác vẫn xanh (analyze C2)
- [X] T011b [P] [US1] Test `listRoomPins_ignoresHistoryClearedAt` — thành viên đã xoá lịch sử trò chuyện vẫn nhận đủ mục ghim như mọi thành viên khác (FR-010a). Bảo vệ quyết định clarify: danh sách ghim là trạng thái chung, KHÔNG lọc theo mốc ẩn riêng (analyze C1)

### Implementation for User Story 1

- [X] T012 [US1] Mở `resolveChannel` trong `chat-backend/src/main/java/com/example/chat/chat/pin/PinService.java`: thêm nhánh trả `ChannelNames.room(conv.getId())` khi hội thoại là nhóm; giữ nguyên nhánh DM và lỗi `UNSUPPORTED` cho loại hội thoại khác (FR-001, research R1)
- [X] T013 [US1] Chuyển `listPinsForDm` trong `chat-backend/src/main/java/com/example/chat/chat/pin/PinService.java` sang dùng `MessageService.buildPayload(...)` thay cho đoạn dựng payload thủ công (~40 dòng) — research R3. **Chạy lại toàn bộ `PinControllerIT` ngay sau task này và đối chiếu với mốc T001** (SC-007)
- [X] T014 [US1] Thêm `listPinsForRoom(callerId, roomId, from, before)` vào `chat-backend/src/main/java/com/example/chat/chat/pin/PinService.java` theo 7 bước ở mục B2 của [plan.md](plan.md): guard nhóm → guard thành viên → pin rows `pinnedAt DESC` cắt 50 → bỏ mục trỏ tin đã xoá → `buildPayload` → `eventsInWindow` → **không** lọc `history_cleared_at` (FR-007, FR-008, FR-008a, FR-010, FR-010a)
- [X] T015 [US1] Thêm `GET /api/rooms/{roomId}/pins` vào `chat-backend/src/main/java/com/example/chat/chat/pin/PinController.java` với 2 query param tuỳ chọn `from` / `before`, trả `RoomPinsResponse` (FR-007, contracts)
- [X] T016 [US1] Thêm `listPinsRoom(String roomId, {int? from, int? before})` vào `chat_frontend/lib/data/room_repository.dart` — gọi `/api/rooms/{roomId}/pins`, parse thành `(List<PinnedMessage>, List<PinEventEntry>)`, tái sử dụng model sẵn có, không tạo model mới (research R7)
- [X] T017 [US1] Trong nhánh `_isRoom` của `_loadHistory` tại `chat_frontend/lib/features/chat/chat_screen.dart`: gọi song song `listRoomMessages` + `listPinsRoom` và `notifier.hydratePins(pins)`; xoá comment "chưa support cho room ở phase này" (FR-018)
- [X] T018 [US1] Sửa `_buildPinnedItems` trong `chat_frontend/lib/features/chat/chat_screen.dart`: khi ở nhóm, `senderLabel` resolve qua `msg.senderName ?? _roomMembers[msg.from]?.displayName` thay vì `_displayName` (tên nhóm) — **research R6, lỗi chắc chắn xảy ra nếu bỏ qua**
- [X] T019 [US1] Xử lý `onTapItem` khi tin ghim không có trong khung chat tại `chat_frontend/lib/features/chat/chat_screen.dart`: hiện `AppToast.show(context, ...)` báo không tới được tin, không im lặng (FR-010b)

**Checkpoint**: Ghim/bỏ ghim trong nhóm chạy end-to-end, banner hiện đúng tên người gửi. MVP dùng được.

---

## Phase 4: User Story 2 — Mọi thành viên thấy thay đổi ngay lập tức (Priority: P2)

**Goal**: Ghim/bỏ ghim đồng bộ realtime tới mọi thành viên đang mở nhóm, kèm dấu vết trong dòng thời gian.

**Independent Test**: Hai thiết bị cùng mở một nhóm; ghim ở máy A → máy B thấy banner đổi và thấy chip dấu vết, không thao tác gì thêm.

**Lưu ý**: phần lớn đường realtime đã chạy sẵn nhờ T012 (publish lên `chat:room:{id}`) và vì frontend parse/xử lý pin event không rẽ nhánh theo loại hội thoại (research R10 trong khảo sát). Story này chủ yếu là **dấu vết lịch sử** và **nhãn tên**.

### Tests for User Story 2 ⚠️

- [X] T020 [P] [US2] Test `listRoomPins_returnsPinEventsInWindow` trong `chat-backend/src/test/java/com/example/chat/chat/pin/PinControllerIT.java` — `events` chỉ chứa dấu vết trong cửa sổ `from`/`before` truyền vào (FR-014)
- [X] T021 [P] [US2] Test `pinThenUnpin_logsTwoEventsWithDistinctIds` trong cùng file — mỗi lần chuyển trạng thái thật sự sinh đúng một dấu vết, id khác nhau (FR-013, SC-008)

### Implementation for User Story 2

- [X] T022 [US2] Nạp `events` trả về từ `listPinsRoom` vào `_pinEvents` trong `chat_frontend/lib/features/chat/chat_screen.dart`, khử trùng lặp qua `_seenPinEventIds` đã có (FR-015, SC-008)
- [X] T023 [US2] Sửa nhãn actor của chip dấu vết trong `chat_frontend/lib/features/chat/chat_screen.dart` (chỗ hiện dùng `_displayName`): khi ở nhóm resolve `ev.actorId` qua `_roomMembers` — **research R6**
- [X] T024 [US2] Kiểm tra lại đường đồng bộ sau khi kết nối realtime phục hồi trong `chat_frontend/lib/features/chat/chat_screen.dart` cũng gọi `listPinsRoom` cho nhóm (nhánh reconnect hiện chỉ gọi `listPinsDm`) (FR-023)

**Checkpoint**: Hai máy đồng bộ banner + chip; tên hiển thị đúng người, không phải tên nhóm.

---

## Phase 5: User Story 3 — Mở lại nhóm vẫn thấy đầy đủ tin đã ghim (Priority: P3)

**Goal**: Danh sách ghim bền qua phiên, kể cả tin đã trôi rất xa; bấm vào banner nhảy tới đúng tin.

**Independent Test**: Ghim một tin cũ, thoát hẳn app, mở lại nhóm → banner vẫn hiện; bấm vào → khung chat nhảy tới đúng tin.

### Tests for User Story 3 ⚠️

- [X] T025 [P] [US3] Test `listRoomPins_capsAtFiftyMostRecent` trong `chat-backend/src/test/java/com/example/chat/chat/pin/PinControllerIT.java` — nhóm có > 50 tin ghim chỉ trả 50 mục mới nhất (FR-008a, SC-010)
- [X] T026 [P] [US3] Test `listRoomPins_skipsPinsPointingToDeletedMessage` trong cùng file — mục ghim trỏ tin đã xoá cứng bị loại, không gây lỗi (FR-010)

### Implementation for User Story 3

- [X] T027 [US3] Merge tin ghim nằm ngoài trang lịch sử vừa tải vào `_messages` ở nhánh `_isRoom` của `chat_frontend/lib/features/chat/chat_screen.dart` — dùng đúng pattern smart-merge mà nhánh DM đang dùng, để banner và nhảy-tới-tin hoạt động (FR-019, SC-004)
- [X] T028 [US3] Khi tải trang lịch sử cũ hơn trong nhóm, gọi `listPinsRoom` với cửa sổ `[ts tin cũ nhất trang mới, ts tin cũ nhất trang trước)` để lấy dấu vết khoảng đó tại `chat_frontend/lib/features/chat/chat_screen.dart` (FR-014, mục F4 của plan)

**Checkpoint**: Cả ba story hoạt động độc lập.

---

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: Chống spam, tài liệu, và hàng rào không-hồi-quy.

- [X] T029 [P] Thêm `@RateLimit(type = RateLimitType.USER, capacity = 30, refillTokens = 30, refillSeconds = 60)` lên `setPin` trong `chat-backend/src/main/java/com/example/chat/chat/pin/PinController.java`, ngưỡng đặt qua hằng số có tên (FR-006a, research R5)
- [X] T030 Test `pinMessage_exceedingRateLimit_isRejected` trong `chat-backend/src/test/java/com/example/chat/chat/pin/PinControllerIT.java` — vượt 30 thao tác/phút bị từ chối (FR-006a, SC-009)
- [X] T031 [P] Cập nhật `docs-app-chat/api.md`: bổ sung `GET /api/rooms/{roomId}/pins` và ghi chú `PUT /api/chat/messages/{id}/pin` nay hỗ trợ cả nhóm + có giới hạn tần suất (Definition of Done)
- [X] T032 [P] Cập nhật `docs-app-chat/roadmap.md` đánh dấu ghim tin nhắn nhóm đã hoàn thành
- [X] T033 Chạy `dart format` trên 2 file đã sửa + `flutter test` → **421 pass / 4 fail** (mốc T002 là 382 pass / 12 fail). 4 fail còn lại đều thuộc `test/data/models/sticker_test.dart`, KHÔNG liên quan feature 025: `sticker.dart` đã đổi `maxSide` 120 → 160 ở commit `d1ad1a0` mà test chưa cập nhật theo; cả hai file đều không nằm trong diff của feature này
- [X] T034 Chạy `cd chat-backend && ./mvnw verify` — **672 test, 0 failure, BUILD SUCCESS**. `PinControllerIT`: 26/26 xanh (13 DM cũ + 13 nhóm mới). Cổng SC-007 ĐẠT: gộp đường dựng payload (T013) không làm đỏ bất kỳ test DM nào
- [ ] T035 Thực hiện smoke test tay theo [quickstart.md](quickstart.md) — bắt buộc chạy đủ Nhóm 2 (mục 2.3, 2.4 kiểm tên hiển thị) và Nhóm 5 (hồi quy DM)

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: không phụ thuộc gì, chạy ngay
- **Foundational (Phase 2)**: sau Setup — CHẶN mọi user story
- **US1 (Phase 3)**: sau Foundational
- **US2 (Phase 4)**: sau Foundational; T022–T024 cần T017 (bootstrap nhóm đã nạp pins) đã xong
- **US3 (Phase 5)**: sau Foundational; T027–T028 cần T016 (repository) đã xong
- **Polish (Phase 6)**: sau khi các story cần thiết đã xong

### Điểm phụ thuộc quan trọng

- **T012 chặn gần như mọi thứ**: chưa gỡ chặn kênh thì không ghim được trong nhóm, mọi test US1 đều đỏ
- **T013 là task rủi ro nhất** (chạm đường DM): chạy `PinControllerIT` ngay sau khi làm xong, đừng dồn tới T034 mới phát hiện
- **T014 → T015 → T016 → T017** là chuỗi tuần tự backend → frontend, không song song được
- **T018 và T023** cùng sửa cách resolve tên nhưng ở hai chỗ khác nhau trong cùng file `chat_screen.dart` → không đánh [P] để tránh xung đột sửa file

### Parallel Opportunities

- T001 và T002 (hai mốc baseline, khác hệ)
- Toàn bộ test US1 T006–T011 (cùng file test nhưng khác method; nếu làm song song thì gộp một lần chỉnh sửa file)
- T020, T021 (test US2), T025, T026 (test US3)
- T029, T031, T032 (khác file hoàn toàn)

---

## Parallel Example: User Story 1

```bash
# Viết cụm test US1 trước khi implement (phải FAIL):
Task: "T006 ghim trong nhóm → 200"
Task: "T007 thành viên khác bỏ ghim → 200"
Task: "T008 người ngoài nhóm → 403"
Task: "T009 ghim lại idempotent"
Task: "T010 list pins từ người ngoài nhóm → 403"
Task: "T011 list pins đúng thứ tự"
```

---

## Implementation Strategy

### MVP First (chỉ User Story 1)

1. Phase 1 Setup — lấy mốc baseline
2. Phase 2 Foundational
3. Phase 3 US1
4. **DỪNG VÀ KIỂM**: ghim/bỏ ghim trong nhóm chạy, banner đúng tên người
5. Đây đã là bản vá cho lỗi "bấm ghim thì báo lỗi" đang tồn tại — có thể deploy

### Incremental Delivery

1. Setup + Foundational → nền sẵn sàng
2. US1 → kiểm độc lập → deploy (MVP, vá luôn lỗi UX hiện tại)
3. US2 → kiểm bằng 2 thiết bị → deploy
4. US3 → kiểm bền qua phiên → deploy
5. Polish → chống spam + tài liệu + cổng hồi quy

---

## Yêu cầu đã thoả bởi code sẵn có (không có task riêng)

Ghi lại để reviewer không tưởng bị bỏ sót (analyze N1):

| FR | Vì sao không cần task |
|---|---|
| FR-006 (mỗi tin tối đa một trạng thái ghim) | `message_pins` đã lấy `message_id` làm khoá chính |
| FR-012 (sự kiện đủ thông tin dựng banner + dấu vết) | `PinDtos.PinEvent` đã mang đủ 10 trường, dùng chung cho DM và nhóm |
| FR-016 (không gửi thông báo đẩy) | Đường pin chưa từng có nhánh push; không thêm gì nghĩa là đã thoả |
| FR-021 (nhãn "Ghim"/"Bỏ ghim" theo trạng thái) | Menu đã đọc `interactions.isPinned(...)`; đúng ngay khi T017 nạp pins |
| FR-022 (hoàn tác + báo lỗi khi thất bại) | `togglePin` dùng chung với DM, đã có sẵn xử lý lỗi |

## Notes

- Tổng: **37 task** — Setup 2, Foundational 3, US1 16, US2 5, US3 4, Polish 7
- Không có migration nào trong feature này (data-model.md)
- `[P]` = khác file, không phụ thuộc task chưa xong
- Commit sau mỗi task hoặc nhóm task logic, theo Conventional Commits
- Rủi ro cao nhất không phải backend mà là **nhãn tên người trong nhóm** (T018, T023) — xem research R6
