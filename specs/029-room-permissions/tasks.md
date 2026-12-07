# Tasks: Quyền & cấu hình nhóm

**Input**: Design documents from `/specs/029-room-permissions/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/room-settings-api.yaml](contracts/room-settings-api.yaml)

**Tests**: Theo Constitution Nguyên tắc VI (NON-NEGOTIABLE) — 2 endpoint mới phải có integration test happy + error. Ngoài ra mỗi cờ cần ít nhất một test chứng minh nó **chặn thật**, không chỉ test lưu và đọc lại được giá trị. Bảy lối rò lịch sử mỗi lối một test riêng.

**Organization**: Task nhóm theo user story để mỗi story triển khai và kiểm thử độc lập được.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: chạy song song được (khác file, không phụ thuộc task chưa xong)
- **[Story]**: user story mà task phục vụ (US1…US5)

## Path Conventions

- Backend: `chat-backend/src/main/java/com/example/chat/`, migration ở `chat-backend/src/main/resources/db/migration/`, test ở `chat-backend/src/test/java/com/example/chat/`
- Frontend: `chat_frontend/lib/`, test ở `chat_frontend/test/`

---

## Phase 1: Setup

**Purpose**: Lược đồ CSDL và tầng truy cập dữ liệu — nền của mọi thứ còn lại.

- [X] T001 Tạo migration `chat-backend/src/main/resources/db/migration/V55__room_settings.sql` (**V55 chứ không phải V49** — V49..V54 đã bị feature 030/031 chiếm trong lúc 029 nằm chờ): bảng `room_settings` với 7 cột boolean NOT NULL, `updated_at`, `updated_by`, PK + FK CASCADE tới `conversations(id)` theo [data-model.md](data-model.md). Mặc định `allow_member_edit_profile = false`, sáu cột còn lại `true`.
- [X] T002 Thêm câu backfill vào cùng file V49: chèn hàng mặc định cho mọi `conversations` có `type = 'room'`, dùng `ON CONFLICT DO NOTHING` để migration chạy lại được.
- [X] T003 [P] Tạo entity `chat/room/settings/RoomSettingsEntity.java` — 7 trường boolean, `conversationId` là `@Id`, không dùng `@Data` cho entity (Constitution I).
- [X] T004 [P] Tạo `chat/room/settings/RoomSettingsRepository.java` kế thừa `JpaRepository<RoomSettingsEntity, String>`.

**Checkpoint**: `./mvnw test` chạy được, Flyway lên V49 sạch trên Testcontainers.

---

## Phase 2: Foundational (Blocking Prerequisites)

**⚠️ CRITICAL**: Không story nào bắt đầu được trước khi phase này xong. Đây là cổng quyền, đường đọc/ghi cấu hình, và màn hình để gạt cờ — mọi story đều dùng.

### Backend — cổng quyền dùng chung

- [X] T005 Tạo enum `chat/room/RoomPermission.java`: 5 hằng (`EDIT_ROOM_PROFILE`, `PIN_CONTENT`, `CREATE_NOTE`, `CREATE_POLL`, `SEND_MESSAGE`), mỗi hằng mang thông điệp từ chối tiếng Việt theo bảng ở [data-model.md](data-model.md). Không đưa 2 cờ hiển thị vào enum — chúng không chặn hành động nào.
- [X] T006 Tạo `chat/room/settings/RoomSettingsService.java` với method đọc trả về bộ mặc định khi thiếu hàng (research.md QĐ-B) — đây là điều kiện để nhóm tạo giữa lúc triển khai không chết.
- [X] T007 Mở rộng `chat/room/RoomAccessGuard.java`: thêm `verifyPermission(callerId, conversationId, permission)` theo đúng thứ tự luật ở [plan.md](plan.md) mục 2 — không phải nhóm thì trả về ngay, không phải thành viên thì 403 `NOT_A_MEMBER`, là admin thì cho qua, còn lại tra cờ. Mã lỗi khi cờ tắt: `PERMISSION_DENIED`.
- [X] T008 [P] Gom 3 bản sao `verifyCreatorOrAdmin` (`chat/note/NoteService.java:259`, `chat/poll/PollService.java:217`, `chat/appointment/AppointmentService.java:336`) thành một helper dùng chung đặt cạnh guard. **Giữ ngữ nghĩa riêng** — đây là "ai sửa được nội dung đã có", KHÔNG trộn vào `RoomPermission` (research.md QĐ-F).
- [X] T009 Viết unit test `chat-backend/src/test/java/com/example/chat/chat/room/RoomAccessGuardTest.java` cho `verifyPermission`: DM bỏ qua, không phải thành viên → 403, admin luôn qua, member theo cờ. `@DisplayName` tiếng Việt, `@Nested` theo nhánh.

### Backend — đọc/ghi cấu hình

- [X] T010 Tạo `chat/room/settings/RoomSettingsDtos.java` — record request/response 7 trường theo [contracts/room-settings-api.yaml](contracts/room-settings-api.yaml), validation `@NotNull` từng trường.
- [X] T011 Tạo `chat/room/settings/RoomSettingsController.java`: `GET /api/rooms/{roomId}/settings` (mọi thành viên — FR-005) và `PUT` (chỉ admin — FR-006). Controller chỉ nhận HTTP và gọi service, không chứa logic (Constitution II).
- [X] T012 Hoàn thiện `RoomSettingsService`: ghi trọn bộ 7 cờ (người ghi sau thắng), cập nhật `updated_at`/`updated_by`, trả về giá trị sau khi ghi.
- [X] T013 [P] Thêm sự kiện `room.settings.updated` vào `common/realtime/RealtimeEvents.java` — payload mang **toàn bộ** 7 cờ, không phải delta (research.md QĐ-E).
- [X] T014 Publish sự kiện qua `OutboxService.saveEvent(ChannelNames.room(roomId), payload)` sau mỗi lần ghi thành công (FR-022).
- [X] T015 Chèn hàng cấu hình mặc định khi tạo nhóm trong `chat/room/RoomService.java` — giữ tính idempotent, chèn trùng không được ném lỗi.
- [X] T016 Viết `chat-backend/src/test/java/com/example/chat/chat/room/settings/RoomSettingsControllerIT.java`: GET bởi thành viên thường → 200; GET bởi người ngoài → 403; GET nhóm chưa có hàng → 200 với bộ mặc định; PUT bởi admin → 200 + giá trị mới; PUT bởi thành viên thường → 403; PUT với id của DM → 404 (FR-004).

### Frontend — nguồn sự thật cho cấu hình

- [X] T017 [P] Tạo `chat_frontend/lib/data/models/room_settings.dart` — 7 trường bool bất biến, `fromJson`/`toJson`, `copyWith`, và hằng `RoomSettings.defaults` khớp đúng bảng mặc định để giao diện không nhấp nháy lúc chưa nạp xong.
- [X] T018 Thêm `getRoomSettings(roomId)` và `updateRoomSettings(roomId, settings)` vào `chat_frontend/lib/data/room_repository.dart`.
- [X] T019 Tạo `chat_frontend/lib/features/chat/room/room_settings_provider.dart` — Riverpod family theo `roomId`, nạp lần đầu qua repository và nghe sự kiện `room.settings.updated` trên kênh nhóm để tự cập nhật (FR-022).
- [X] T020 Viết `chat_frontend/test/features/chat/room/room_settings_provider_test.dart` — nạp lần đầu, cập nhật khi có sự kiện realtime, giữ `defaults` khi lỗi mạng. Mock bằng `mocktail`.

### Frontend — màn hình gạt cờ

- [X] T021 Sửa `chat_frontend/lib/features/chat/room/widgets/room_manage_view.dart`: bỏ toàn bộ `bool` cục bộ trong `_PermissionRow`/`_SwitchesSection`, đọc từ `roomSettingsProvider`. Xoá luôn các toast "đang phát triển" của 7 mục thuộc phạm vi.
- [X] T022 Cập nhật lạc quan khi gạt cờ: đổi giao diện ngay, gọi repository, thất bại thì trả về giá trị cũ kèm `AppToast.show` báo lý do.
- [X] T023 Chặn lối vào sửa với người không phải admin: thành viên thường không thấy nút "Quản lý nhóm"; nếu màn hình đang mở mà bị hạ quyền thì rời khỏi trạng thái chỉnh sửa được (FR-024, Edge Case đầu tiên của spec).
- [X] T024 Viết `chat_frontend/test/features/chat/room/room_manage_view_test.dart` — màn hình này hiện **chưa có test nào**. Kiểm: hiển thị đúng giá trị từ provider, gạt cờ gọi repository, lỗi thì hoàn nguyên.

**Checkpoint**: Bật/tắt được cả 7 cờ, giá trị lưu bền và đồng bộ sang thiết bị khác. Chưa cờ nào có hiệu lực — đó là việc của các phase sau.

---

## Phase 3: User Story 1 — Trưởng nhóm siết quyền của thành viên (P1) 🎯 MVP

**Goal**: Bốn quyền tạo nội dung (đổi tên/ảnh nhóm, ghim, tạo ghi chú/nhắc hẹn, tạo bình chọn) có hiệu lực thật ở server.

**Independent Test**: Tắt "Tạo mới bình chọn", đăng nhập tài khoản thành viên thường ở thiết bị khác → không tạo được và nhận thông báo rõ ràng; bật lại thì tạo được ngay.

### Thực thi ở server

- [X] T025 [US1] Gắn `verifyPermission(..., EDIT_ROOM_PROFILE)` vào `chat/room/RoomService.java` (đổi tên nhóm), thay cho `verifyAdmin` cứng.
- [X] T026 [US1] Dọn `avatar/AvatarService.java:203-212`: xoá `requireAdmin` tự viết, dùng `RoomAccessGuard.verifyPermission(..., EDIT_ROOM_PROFILE)`. **Bỏ qua bước này là quyền "đổi ảnh nhóm" không có hiệu lực** — ảnh nhóm đi qua endpoint riêng, không qua `PUT /api/rooms/{id}`.
- [X] T027 [P] [US1] Gắn `PIN_CONTENT` vào `chat/pin/PinService.java` — thay `ensureMember` ở đường ghim tin nhắn (`PinService.java:96`).
- [X] T028 [P] [US1] Gắn `PIN_CONTENT` vào đường ghim ghi chú `chat/note/NoteService.java:151`. Đây là chỗ hành vi **nới ra** so với hiện tại (FR-010a) — trước đây chỉ người tạo hoặc admin ghim được.
- [X] T029 [P] [US1] Ghim bình chọn đi qua `PinService` (ghim tin nhắn chứa bình chọn), không có đường riêng trong `PollService` — T027 đã phủ.
- [X] T030 [P] [US1] Gắn `CREATE_NOTE` vào `chat/note/NoteService.java:80` (tạo ghi chú) và `chat/appointment/AppointmentService.java` (tạo nhắc hẹn).
- [X] T031 [P] [US1] Gắn `CREATE_POLL` vào `chat/poll/PollService.java:210` (tạo bình chọn).

### Ẩn lối vào ở client

- [X] T032 [P] [US1] Ẩn nút đổi tên/ảnh nhóm với thành viên thường khi cờ tắt — trong `chat_frontend/lib/features/chat/room/widgets/` và `room_avatar_modal.dart`.
- [X] T033 [P] [US1] Ẩn hành động ghim trong menu tin nhắn, menu ghi chú và menu bình chọn khi cờ tắt.
- [X] T034 [P] [US1] Ẩn lối tạo ghi chú/nhắc hẹn và tạo bình chọn khi cờ tương ứng tắt.

### Test

- [X] T035 [US1] Test integration cho từng quyền: thành viên thường bị 403 khi cờ tắt, admin vẫn qua, thành viên thường qua khi cờ bật. Ưu tiên gộp theo file service sẵn có (`NoteControllerIT`, `PollControllerIT`, `PinControllerIT`, `RoomControllerIT`, `AvatarControllerIT`).
- [X] T036 [US1] Test FR-014: nội dung đã ghim từ trước vẫn còn sau khi tắt cờ ghim — cờ chỉ chi phối hành động mới.
- [X] T037 [US1] Test FR-015: thành viên thường vẫn sửa/xoá được ghi chú và bình chọn **do chính họ tạo** dù quyền tạo mới đã tắt. Đây là chỗ dễ làm hỏng nhất khi gom quyền.

**Checkpoint**: US1 chạy độc lập được — bốn quyền có hiệu lực, các story sau chưa cần tồn tại.

---

## Phase 4: User Story 2 — Khoá nhóm, chỉ trưởng/phó nhóm được gửi tin (P1)

**Goal**: Tắt "Gửi tin nhắn" là thành viên thường không gửi được tin, và biết lý do ngay tại ô soạn.

**Independent Test**: Tắt cờ → ô soạn tin của thành viên thường vô hiệu kèm lý do; trưởng nhóm vẫn gửi được; bật lại thì dùng được ngay.

- [X] T038 [US2] Gắn `verifyPermission(..., SEND_MESSAGE)` vào `chat/room/RoomMessageService.java:83` — chặn mọi loại tin nhắn: chữ, ảnh, tệp, nhãn dán, chuyển tiếp (FR-013).
- [X] T039 [US2] Kiểm chứng **không** chặn nhầm: thả cảm xúc, bỏ phiếu bình chọn, trả lời Q&A phải đi đường khác và không qua cổng `SEND_MESSAGE` (FR-013a).
- [X] T040 [US2] Vô hiệu ô soạn tin trong `chat_frontend/lib/features/chat/widgets/message_composer.dart` khi cờ tắt và người dùng không phải admin, kèm lý do hiển thị tại chỗ. **Giữ nguyên nội dung đang gõ dở** (US2 kịch bản 3).
- [X] T041 [US2] Chỉ vô hiệu ô soạn, không khoá cả màn chat — nút thả cảm xúc và bỏ phiếu vẫn dùng được.
- [X] T042 [US2] Sinh tin nhắn hệ thống khi cờ này đổi giá trị, dùng đúng đường persist mà tin "Nhóm đã được tạo" đang dùng (FR-024a).
- [X] T043 [US2] Test integration: thành viên thường gửi tin khi nhóm khoá → 403 `PERMISSION_DENIED`, admin → 200, và **không tin nào lọt vào CSDL** khi bị từ chối.
- [X] T044 [US2] Test: bỏ phiếu bình chọn và thả cảm xúc vẫn thành công trong lúc nhóm bị khoá (SC-008).
- [X] T045 [P] [US2] Widget test cho ô soạn tin ở trạng thái vô hiệu, trong `chat_frontend/test/features/chat/widgets/message_composer_test.dart`.

**Checkpoint**: US2 độc lập với US1 — có thể triển khai riêng.

---

## Phase 5: User Story 3 — Phân biệt tin nhắn của trưởng/phó nhóm (P2)

**Goal**: Tin của trưởng/phó nhóm mang nhãn phân biệt khi cờ bật.

**Independent Test**: Bật cờ, gửi một tin bằng trưởng nhóm và một tin bằng thành viên → chỉ tin trưởng nhóm có nhãn; tắt cờ thì nhãn biến mất ở mọi thiết bị.

- [X] T046 [US3] Thêm `senderRole` vào `chat/dm/DmDtos.java` `MessagePayload` (chỉ có giá trị với tin nhóm).
- [X] T047 [US3] Gắn `senderRole` ở `chat/room/RoomMessageService.java` cho cả đường gửi tin và đường lịch sử. Ở lịch sử phải nạp vai trò theo lô — **không** query mỗi tin một lần.
- [X] T048 [US3] Hiển thị nhãn "Trưởng nhóm"/"Phó nhóm" trên `chat_frontend/lib/features/chat/widgets/message_bubble.dart`, bật/tắt theo `highlightAdminMessages` từ provider.
- [X] T049 [US3] Test: `senderRole` có mặt trong payload gửi tin và payload lịch sử của nhóm; DM không có trường này.
- [X] T050 [P] [US3] Widget test: nhãn hiện khi cờ bật, biến mất khi cờ tắt kể cả với tin cũ (FR-017).

---

## Phase 6: User Story 4 — Thành viên mới không đọc được chuyện cũ (P2)

**Goal**: Tắt cờ thì mỗi người chỉ thấy nội dung từ mốc tham gia gần nhất của mình.

**Independent Test**: Trong nhóm đã có lịch sử, tắt cờ rồi thêm thành viên mới → họ chỉ thấy nội dung phát sinh từ lúc được thêm.

**⚠️ Đây là phase dễ để lọt nhất.** Bảy lối đọc, mỗi lối một test riêng — chặn hàng tin mà quên tìm kiếm là coi như chưa làm.

- [X] T051 [US4] Thêm hàm tính `visibleFrom = max(historyClearedAt, cờ bật ? EPOCH : joinedAt)` ở tầng service, dùng chung cho mọi lối đọc (research.md QĐ-C).
- [X] T052 [US4] Sửa 3 truy vấn trong `chat/message/MessageRepositoryImpl.java` (dòng ~170, ~199, ~237): thay biểu thức `COALESCE(history_cleared_at, epoch)` bằng tham số `visibleFrom` truyền từ service. **Không** join `room_settings` trong SQL.
- [X] T053 [US4] Áp `visibleFrom` cho chế độ nhảy tới tin trong `chat/message/MessageHistoryWindow.java` — bookmark và kết quả tìm kiếm đi đường này.
- [X] T054 [P] [US4] Áp cho tìm kiếm tin nhắn trong `chat/conversation/search/`. **Chưa có test**: tìm kiếm hiện chỉ có endpoint cho hội thoại 1-1 (`GET /api/chat/dm/{peerId}/search`), chưa có đường tìm trong nhóm — code đã gắn sàn sẵn, test viết cùng lúc với endpoint đó.
- [X] T055 [P] [US4] Áp cho 4 chỗ trong `chat/conversation/ConversationSummaryRepository.java` — bản xem trước ở danh sách hội thoại là lối rò dễ quên nhất vì nó không nằm trong màn chat.
- [X] T056 [P] [US4] Áp cho danh sách ghim trong `chat/pin/PinService.java`.
- [X] T057 [P] [US4] Áp cho trích dẫn trả lời — phần dựng `parent` trong `chat/message/MessageService.java` `buildPayload`.
- [X] T058 [P] [US4] Áp cho đường liệt kê ghi chú (`NoteService`), bình chọn (`PollService`), nhắc hẹn (`AppointmentService`) — FR-020a, phần phát sinh từ stage clarify.
- [X] T059 [US4] Sinh tin nhắn hệ thống khi cờ này đổi giá trị (FR-024a).
- [X] T060 [US4] Test integration cho **từng** lối trong bảy lối trên: thành viên mới không thấy nội dung cũ, thành viên cũ vẫn thấy đủ (FR-020, FR-020a, SC-007).
- [X] T061 [US4] Test FR-019: bật lại cờ thì thành viên mới đọc được toàn bộ lịch sử ngay — giới hạn đánh giá tại thời điểm đọc, không đóng băng lúc tham gia.
- [X] T062 [US4] Test US4 kịch bản 4: người rời nhóm rồi vào lại chỉ thấy từ lần tham gia **gần nhất**.

---

## Phase 7: User Story 5 — Không hứa những gì chưa làm được (P3)

**Goal**: Ba mục ngoài phạm vi trình bày trung thực là chưa dùng được.

**Independent Test**: Mở màn Quản lý nhóm → ba mục đó không gạt được và trạng thái "chưa dùng được" là hiển nhiên.

- [X] T063 [US5] Trong `room_manage_view.dart`, đặt "Chế độ phê duyệt thành viên mới", "Cho phép dùng link tham gia nhóm" và "Chặn khỏi nhóm" ở trạng thái vô hiệu kèm dấu hiệu "sắp có". Không được trông như đang bật hay đang tắt (FR-025).
- [X] T064 [P] [US5] Bỏ toast "đang phát triển" của ba mục này — mục vô hiệu không cần giải thích bằng thông báo bật lên.
- [X] T065 [P] [US5] Widget test: ba mục không phản ứng khi chạm và không mang trạng thái bật/tắt.

---

## Phase 8: Polish & Cross-Cutting

- [X] T066 [P] Cập nhật `docs-app-chat/api.md`: 2 endpoint mới, trường `senderRole`, và nhánh 403 `PERMISSION_DENIED` mới ở 9 endpoint sẵn có (danh sách ở cuối [contracts/room-settings-api.yaml](contracts/room-settings-api.yaml)).
- [X] T067 [P] Ghi chú phát hành nêu rõ **FR-010a**: quyền ghim ghi chú được nới ra so với trước. Đây là ngoại lệ duy nhất của nguyên tắc bảo toàn hành vi, người dùng nhóm cần biết.
- [X] T068 [P] Chạy `dart format .` trong `chat_frontend/` trước khi commit (Constitution I).
- [X] T069 Chạy `make backend-test` và `make frontend-test`, cả hai phải xanh.
- [ ] T070 Kiểm thử tay theo [quickstart.md](quickstart.md) — bảy kịch bản, cần hai tài khoản và hai thiết bị. Đặc biệt kịch bản 4 (bảy lối rò) và kịch bản 7 (DM không đổi hành vi).

---

## Dependencies

```
Phase 1 (Setup)
    ↓
Phase 2 (Foundational) ── BLOCKING: mọi story đều cần cổng quyền + provider + màn hình gạt cờ
    ↓
    ├─► Phase 3 (US1, P1) ─┐
    ├─► Phase 4 (US2, P1) ─┤
    ├─► Phase 5 (US3, P2) ─┼─► Phase 8 (Polish)
    ├─► Phase 6 (US4, P2) ─┤
    └─► Phase 7 (US5, P3) ─┘
```

Bốn story US1–US4 **độc lập với nhau** sau khi Phase 2 xong — triển khai song song hoặc lần lượt tuỳ nguồn lực. US5 độc lập hoàn toàn, có thể làm bất cứ lúc nào sau Phase 2.

### Phụ thuộc nội bộ đáng lưu ý

- T007 (guard) chặn toàn bộ Phase 3 và T038.
- T019 (provider) chặn T021–T024 và mọi task ẩn/hiện nút ở client.
- T051 (hàm tính `visibleFrom`) chặn T052–T058 — làm trước, các lối còn lại chạy song song được.
- T026 (dọn `AvatarService`) không được bỏ qua: bỏ thì quyền đổi ảnh nhóm không có hiệu lực, và test T035 sẽ không bắt được nếu chỉ thử qua `PUT /api/rooms/{id}`.

---

## Parallel Execution

**Trong Phase 2** — ba nhánh chạy song song sau khi T007 xong:

```
Nhánh A (backend cấu hình):  T010 → T011 → T012 → T014 → T016
Nhánh B (realtime):          T013
Nhánh C (frontend):          T017 → T018 → T019 → T021 → T022 → T024
```

**Trong Phase 3** — T027, T028, T029, T030, T031 khác file, chạy song song được; T032, T033, T034 cũng vậy.

**Trong Phase 6** — sau T051: T054, T055, T056, T057, T058 hoàn toàn song song (khác file, cùng dùng một hàm chung).

---

## Implementation Strategy

**MVP** = Phase 1 + Phase 2 + Phase 3 (US1). Ở mốc này màn Quản lý nhóm đã thôi nói dối: bốn quyền có hiệu lực thật, lưu bền, đồng bộ. Đủ để phát hành.

**Tăng dần**: US2 (khoá nhóm) là giá trị lớn thứ hai và độc lập hoàn toàn với US1 — nên là đợt kế tiếp. US3 và US5 rẻ, gộp chung một đợt được. US4 nặng nhất (bảy lối, ~12 task) nên đi riêng một đợt để không kéo phần còn lại chậm theo.

**Điểm dễ hỏng nhất**: T037 (người tạo vẫn sửa được nội dung của mình) và T060 (bảy lối rò). Cả hai đều là loại lỗi mà test "lưu và đọc lại được giá trị" không bao giờ bắt được.

---

## Tổng kết

| Phase | Story | Số task |
|---|---|---|
| 1 — Setup | — | 4 |
| 2 — Foundational | — | 20 |
| 3 — Siết quyền thành viên | US1 (P1) | 13 |
| 4 — Khoá nhóm | US2 (P1) | 8 |
| 5 — Nhãn trưởng/phó | US3 (P2) | 5 |
| 6 — Giới hạn lịch sử | US4 (P2) | 12 |
| 7 — Ba mục ngoài phạm vi | US5 (P3) | 3 |
| 8 — Polish | — | 5 |
| **Tổng** | | **70** |
