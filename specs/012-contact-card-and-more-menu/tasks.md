---
description: "Task list — Contact Card & More Menu feature 012"
---

# Tasks: Contact Card & More Menu

**Input**: Design documents from `/specs/012-contact-card-and-more-menu/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/contact-api.yaml](contracts/contact-api.yaml)

**Tests**: BẮT BUỘC theo CLAUDE.md DoD — mỗi endpoint mới/extend ≥1 IT cho happy + error path; widget mới ≥1 widget test; model mới ≥1 unit test. `@DisplayName` tiếng Việt + `@Nested` cho backend.

**Organization**: Tasks gom theo user story để implement + test độc lập từng increment.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Parallel-safe (file khác nhau, không phụ thuộc task chưa xong)
- **[Story]**: User story label (US1/US2). Setup/Foundational/Polish KHÔNG label.
- Mỗi task có đường dẫn file cụ thể.

## Path Conventions

- Backend: `chat-backend/src/main/java/com/example/chat/...`, test ở `chat-backend/src/test/java/com/example/chat/...`
- Frontend: `chat_frontend/lib/...`, test ở `chat_frontend/test/...`
- Docs: `docs-app-chat/`

---

## Phase 1: Setup

**Purpose**: Khởi tạo cấu trúc thư mục feature. Không cần thêm dep mới (reuse 008/011).

- [X] T001 [P] Tạo thư mục frontend [chat_frontend/lib/features/chat/contact/](chat_frontend/lib/features/chat/contact/) (mkdir, chứa pick_contact_screen.dart)
- [X] T002 [P] Tạo thư mục test [chat_frontend/test/features/chat/contact/](chat_frontend/test/features/chat/contact/) (mkdir, chứa pick_contact_screen_test.dart)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Migration DB + content-type constant + entity column. PHẢI hoàn tất trước US1.

**⚠️ CRITICAL**: Không user story nào start được trước khi phase này xong.

- [X] T003 Tạo Flyway migration [chat-backend/src/main/resources/db/migration/V13__messages_contact_ref.sql](chat-backend/src/main/resources/db/migration/V13__messages_contact_ref.sql) — ALTER TABLE messages ADD 4 cột nullable: `contact_user_id` VARCHAR(40), `contact_username` VARCHAR(120), `contact_display_name` VARCHAR(255), `contact_avatar_url` VARCHAR(500). KHÔNG FK cứng (soft ref).
- [X] T004 Mở rộng [chat-backend/src/main/java/com/example/chat/chat/message/MessageContentType.java](chat-backend/src/main/java/com/example/chat/chat/message/MessageContentType.java) thêm constant `CONTACT = "contact"`.
- [X] T005 Mở rộng [chat-backend/src/main/java/com/example/chat/chat/message/MessageEntity.java](chat-backend/src/main/java/com/example/chat/chat/message/MessageEntity.java) thêm 4 field `contactUserId`/`contactUsername`/`contactDisplayName`/`contactAvatarUrl` (`@Column(name="contact_*")` nullable) + getter/setter.

**Checkpoint**: Foundation ready — Spring Boot apply V13 lúc khởi động; entity mapping đầy đủ. US1 có thể start.

---

## Phase 3: User Story 1 — Gửi danh thiếp user trong app (Priority: P1) 🎯 MVP

**Goal**: End-to-end MVP — user A mở "..." → "Gửi danh thiếp" → search C → snapshot 4 field → gửi tin contact → B nhận realtime + tap "Mở chat" → DM với C. Bao phủ FR-001, FR-003, FR-005 đến FR-017.

**Independent Test**:
- 3 user A/B/C trong app. A mở DM với B, tap "..." → sheet hiện.
- Tap "Gửi danh thiếp" → modal `/pick-contact` mở, A search C → tap → modal đóng, card C xuất hiện ở phía A.
- B trong vòng 1.5s thấy card C ở phía mình. B tap "Mở chat" → app điều hướng `/chat/<C-id>`.
- Reload alice → history vẫn có card C.

### Backend tests (write before implementation)

- [X] T006 [P] [US1] Test [chat-backend/src/test/java/com/example/chat/chat/dm/DmServiceContactIT.java](chat-backend/src/test/java/com/example/chat/chat/dm/DmServiceContactIT.java) — integration (Testcontainers Postgres) + `@Nested` 2 nhóm: "Happy path" (send contact → 200 + contentType=contact + 4 cột persist + payload field `contact` đủ field; idempotency clientMessageId) và "Validation errors" (INVALID_CONTACT khi userId không tồn tại + CONFLICTING_FIELDS khi text+contact cùng có + EMPTY_MESSAGE khi tất cả null).

### Backend implementation

- [X] T007 [US1] Mở rộng [chat-backend/src/main/java/com/example/chat/chat/dm/DmDtos.java](chat-backend/src/main/java/com/example/chat/chat/dm/DmDtos.java): thêm record `ContactRef(String userId, String username, String displayName, String avatarUrl)`; `SendMessageRequest` thêm field optional `contact ContactRef`; `MessagePayload` thêm field optional `contact ContactRef`; cập nhật `.of()` factory signature thêm `contact` param (recall → safeContact=null).
- [X] T008 [US1] Mở rộng [chat-backend/src/main/java/com/example/chat/chat/dm/DmService.java](chat-backend/src/main/java/com/example/chat/chat/dm/DmService.java): inject `UserRepository` (đã có); trong `persistDmMessage` extend validate exclusive: text/attachment/stickerId/**contact** đúng 1 nhóm → nếu vi phạm `CONFLICTING_FIELDS` hoặc `EMPTY_MESSAGE`; nếu có `contact` → validate `userRepo.findById(contact.userId())` (throws `INVALID_CONTACT` nếu missing); persist 4 cột `contact_*` vào entity, derive contentType=CONTACT. Thêm helper `buildContactRef(MessageEntity m)` đọc 4 cột; cập nhật `toPayload` truyền `contactRef` vào `MessagePayload.of`.
- [X] T009 [US1] Mở rộng callers của `MessagePayload.of()`:
  - [chat-backend/src/main/java/com/example/chat/chat/pin/PinService.java](chat-backend/src/main/java/com/example/chat/chat/pin/PinService.java) — build ContactRef inline từ entity (giống cách 4 cột attachment hiện có).
  - [chat-backend/src/main/java/com/example/chat/chat/bookmark/BookmarkService.java](chat-backend/src/main/java/com/example/chat/chat/bookmark/BookmarkService.java) — tương tự.
- [X] T010 [US1] Mở rộng [chat-backend/src/main/java/com/example/chat/chat/forward/ForwardService.java](chat-backend/src/main/java/com/example/chat/chat/forward/ForwardService.java) — khi forward tin contact (contentType=CONTACT), preserve `content_type=CONTACT` + copy 4 cột `contact_*` sang `MessageEntity` mới; payload publish thêm `contactRef` build inline. Đồng pattern với 011 sticker forward.

### Frontend tests (write before implementation)

- [X] T011 [P] [US1] Test [chat_frontend/test/data/models/contact_ref_test.dart](chat_frontend/test/data/models/contact_ref_test.dart) — parse `ContactRef.fromJson` happy + roundtrip toJson + edge case `avatarUrl` null.
- [X] T012 [P] [US1] Test [chat_frontend/test/features/chat/widgets/message_bubble_contact_test.dart](chat_frontend/test/features/chat/widgets/message_bubble_contact_test.dart) — render đầy đủ avatar + displayName + @username + button "Mở chat"; tap button gọi callback `onOpenChat(userId)`; render khi `isOwnUser=true` → tap show snackbar "Đây là chính bạn", KHÔNG fire callback.
- [X] T013 [P] [US1] Test [chat_frontend/test/features/chat/contact/pick_contact_screen_test.dart](chat_frontend/test/features/chat/contact/pick_contact_screen_test.dart) — mock UserSearchPane với 2 user; tap user → `Navigator.pop` trả về UserSummary đúng (verify qua `Navigator.observer` hoặc widget test routing).

### Frontend implementation

- [X] T014 [P] [US1] Tạo [chat_frontend/lib/data/models/contact_ref.dart](chat_frontend/lib/data/models/contact_ref.dart) — class `ContactRef` (userId/username/displayName/avatarUrl optional) + factory `fromJson` + `toJson` (skip avatarUrl khi null).
- [X] T015 [US1] Mở rộng [chat_frontend/lib/data/models/message.dart](chat_frontend/lib/data/models/message.dart) — thêm field `ContactRef? contact` vào `ChatMessage`; `fromJson` parse `contact`; `copyWith` preserve.
- [X] T016 [US1] Mở rộng [chat_frontend/lib/data/chat_repository.dart](chat_frontend/lib/data/chat_repository.dart) — `sendDm` thêm `ContactRef? contact` named param; body include `if (contact != null) 'contact': contact.toJson()`.
- [X] T017 [US1] Refactor [chat_frontend/lib/features/user_search/user_search_screen.dart](chat_frontend/lib/features/user_search/user_search_screen.dart) — tách phần search logic + result list thành widget chung [chat_frontend/lib/features/user_search/user_search_pane.dart](chat_frontend/lib/features/user_search/user_search_pane.dart) nhận callback `ValueChanged<UserSummary> onTapUser`. `UserSearchScreen` giữ AppBar + wrap pane với callback push `/chat/<user.id>` (behavior cũ).
- [X] T018 [P] [US1] Tạo [chat_frontend/lib/features/chat/contact/pick_contact_screen.dart](chat_frontend/lib/features/chat/contact/pick_contact_screen.dart) — ConsumerWidget với AppBar "Chọn danh thiếp" + wrap `UserSearchPane` với callback `Navigator.of(context).pop(user)` để deliver UserSummary về DM.
- [X] T019 [US1] Mở rộng [chat_frontend/lib/core/router.dart](chat_frontend/lib/core/router.dart) — thêm route `/pick-contact` → `PickContactScreen`. Đảm bảo route push qua go_router trả được result qua `Navigator.pop`.
- [X] T020 [P] [US1] Tạo widget [chat_frontend/lib/features/chat/widgets/message_bubble_contact.dart](chat_frontend/lib/features/chat/widgets/message_bubble_contact.dart) — Row layout: avatar 56×56 trái (reuse `AvatarWithPresence` với seed + avatarUrl) + Column trung (displayName đậm + @username xám) + FilledButton "Mở chat" phải; constraints maxWidth: 280; tap button → if (contact.userId == myId) snackbar "Đây là chính bạn" else `onOpenChat(userId)`.
- [X] T021 [US1] Mở rộng [chat_frontend/lib/features/chat/widgets/message_bubble.dart](chat_frontend/lib/features/chat/widgets/message_bubble.dart) — thêm prop `ContactRef? contact`; nhánh render mới `else if (hasContact && contentType == 'contact') MessageBubbleContact(...)`. Contact card nằm TRONG bubble (không noBubble — giống file 009 card style).
- [X] T022 [US1] Mở rộng [chat_frontend/lib/services/centrifugo_service.dart](chat_frontend/lib/services/centrifugo_service.dart) — verify auto parse field `contact` trong realtime payload qua `ChatMessage.fromJson` (parse đã làm ở T015, không cần code mới — chỉ verify).
- [X] T023 [US1] Mở rộng [chat_frontend/lib/features/chat/chat_screen.dart](chat_frontend/lib/features/chat/chat_screen.dart) — pass `contact: m.contact` vào MessageBubble call site. Thêm method `_pickAndSendContact()`: `final user = await context.push<UserSummary>('/pick-contact')`; nếu non-null → snapshot ContactRef từ user → `chatRepository.sendDm(peerId, '', contact: contactRef)`; lỗi → snackbar.

**Checkpoint**: US1 hoàn tất → end-to-end gửi card thành công. Test backend xanh + flutter test xanh + manual smoke (A↔B↔C).

---

## Phase 4: User Story 2 — Menu "..." gom các stub voice/location/vote (Priority: P2)

**Goal**: Nút "..." trong composer mở bottom sheet "Tuỳ chọn khác" liệt kê 4 action (1 chính active + 3 stub). FR-001, FR-002, FR-004.

**Independent Test**: Mở composer → tap "..." → sheet mở với 4 item. Tap stub (vd "Vị trí") → snackbar "Tính năng đang phát triển", sheet vẫn mở. Tap "Gửi danh thiếp" → sheet đóng + modal pick-contact mở.

### Tests

- [X] T024 [P] [US2] Test [chat_frontend/test/features/chat/widgets/more_actions_sheet_test.dart](chat_frontend/test/features/chat/widgets/more_actions_sheet_test.dart) — render 4 item; tap "Gửi danh thiếp" → callback `onPickContact` fire + sheet đóng; tap "Tin nhắn thoại" / "Vị trí" / "Bình chọn" → snackbar + sheet vẫn mở; tap ngoài sheet → đóng (Material default).

### Implementation

- [X] T025 [P] [US2] Tạo [chat_frontend/lib/features/chat/widgets/more_actions_sheet.dart](chat_frontend/lib/features/chat/widgets/more_actions_sheet.dart) — `MoreActionsSheet` widget với static `open()` helper qua `showModalBottomSheet`. ListView 4 ListTile: Gửi danh thiếp (icon contact_phone_outlined, callback) + 3 stub (mic_none / location_on_outlined / poll_outlined; tap → snackbar). Header "Tuỳ chọn khác" + button đóng.
- [X] T026 [US2] Mở rộng [chat_frontend/lib/features/chat/widgets/message_composer.dart](chat_frontend/lib/features/chat/widgets/message_composer.dart) — thêm prop `VoidCallback? onMore`; trong ComposerActionRail thêm action mới `ComposerAction(icon: Icons.more_horiz, tooltip: 'Tuỳ chọn khác', onTap: widget.onMore ?? _stub)`. Nếu actions hiện đã có "...", thay onTap stub bằng callback parent.
- [X] T027 [US2] Mở rộng [chat_frontend/lib/features/chat/chat_screen.dart](chat_frontend/lib/features/chat/chat_screen.dart) — wire `onMore: () => MoreActionsSheet.open(context: context, onPickContact: _pickAndSendContact)`.

**Checkpoint**: US2 hoàn tất → menu "..." gom các stub + entry point "Gửi danh thiếp".

---

## Phase 5: Polish & Cross-Cutting

**Purpose**: Documentation update, regression, smoke test, e2e manual.

- [X] T028 [P] Cập nhật [docs-app-chat/api.md](docs-app-chat/api.md) — thêm section "Contact Card (feature 012)" với mô tả mở rộng `POST /messages` (contact field) + error codes (INVALID_CONTACT/CONFLICTING_FIELDS).
- [X] T029 [P] Cập nhật [docs-app-chat/data-model.md](docs-app-chat/data-model.md) — thêm 4 cột messages.contact_* (soft FK).
- [X] T030 [P] Cập nhật [docs-app-chat/centrifugo-integration.md](docs-app-chat/centrifugo-integration.md) — thêm `contact` field trong realtime payload + enum contentType=contact.
- [X] T031 [P] Tick [docs-app-chat/roadmap.md](docs-app-chat/roadmap.md) — mục Giai đoạn 4 hoặc tạo entry riêng cho 012 với tóm tắt 2-3 dòng.
- [X] T032 Chạy [quickstart.md](specs/012-contact-card-and-more-menu/quickstart.md) end-to-end manual (3 user A/B/C): verify 10 bước + cross-cutting smoke (reply/forward/react/bookmark/recall/hide-for-me trên card) + privacy verify (DevTools Network).
- [X] T033 Chạy `mvn verify` (backend) + `flutter analyze` + `flutter test` tất cả xanh; fix bất kỳ test nào fail.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: Không phụ thuộc — chạy ngay.
- **Foundational (Phase 2)**: Sau Setup. **BLOCKS mọi user story**. T003 (migration) → T004 (constant) → T005 (entity column).
- **US1 (Phase 3)**: Sau Foundational. Backend (T006-T010) và Frontend (T011-T023) có thể song song giữa 2 team. Trong cùng side: tests trước impl. Refactor T017 (UserSearchPane) nên làm trước T018 (PickContactScreen) vì T018 reuse.
- **US2 (Phase 4)**: Sau US1 (vì `_pickAndSendContact` đã có từ T023). 3 task nhỏ.
- **Polish (Phase 5)**: Sau khi US1+US2 đã merge.

### User Story Dependencies

- **US1 (P1)**: MVP — không phụ thuộc story khác.
- **US2 (P2)**: Phụ thuộc US1 (để có entry "Gửi danh thiếp" hoạt động) — nhưng có thể implement parallel nếu callback `onPickContact` stub `_showComingSoon` cho đến khi US1 wire xong.

### Within Each User Story

- Tests viết trước implementation (TDD theo CLAUDE.md DoD).
- Backend: DTO → service → forward extension → callers update.
- Frontend: model → repository extend → widget → screen wiring.

### Parallel Opportunities

- T001 T002: 2 dir độc lập.
- T006 (test) + T011 T012 T013 (test FE): file riêng → parallel.
- T014 + T018 + T020 + T025: 4 file độc lập (model + 3 widget) → parallel.
- T024 (test US2) + T011-T013 (test US1): file riêng → parallel.
- T028-T031: 4 doc file riêng → parallel.

---

## Parallel Example: US1 Frontend models + widgets

```bash
# Sau khi backend US1 commit + T017 (UserSearchPane refactor) xong:
Task: "T014 Tạo ContactRef model"
Task: "T018 Tạo PickContactScreen"
Task: "T020 Tạo MessageBubbleContact widget"

# Sau khi 3 file trên xong:
Task: "T015 Mở rộng ChatMessage thêm contact"
Task: "T016 Mở rộng ChatRepository.sendDm"
Task: "T019 Router add /pick-contact"
```

---

## Implementation Strategy

### MVP First (US1 only)

1. Phase 1: Setup (T001–T002)
2. Phase 2: Foundational (T003–T005) — **BLOCKS**
3. Phase 3: US1 (T006–T023) — MVP gửi card end-to-end
4. **STOP & VALIDATE**: A gửi card C cho B → B nhận realtime → B tap "Mở chat" → mở DM với C. Pass → merge MVP.

### Incremental Delivery

1. Setup + Foundational → migration apply, entity sẵn sàng.
2. US1 → Test độc lập → merge → user gửi card được (nhưng còn vào qua "Gửi danh thiếp" stub gì đó).
3. US2 → Test độc lập → merge → nút "..." gom menu chính thức.
4. Polish → docs + manual e2e + final test suite.

### Parallel Team Strategy

- Dev A: Foundational (T003–T005) + Backend US1 (T006–T010).
- Dev B: Frontend US1 (T011–T023) — bắt đầu sau khi DTO contract của T007 commit (mock được response).
- Dev B sau MVP: US2 (T024–T027).
- Dev A sau MVP: Polish docs (T028–T031).

---

## Notes

- [P] = file khác nhau, an toàn parallel.
- [Story] = trace tới user story cụ thể.
- Test trước impl theo CLAUDE.md (DoD).
- Commit theo Conventional Commits, scope `feat(012)` hoặc `test(012)` / `refactor(012)`.
- Migration V13 chỉ apply khi backend khởi động sau merge; rollback bằng revert + viết V14 drop.
- Refactor T017 (UserSearchPane) là cross-cutting — sẽ benefit cho feature future cần search-then-pick patterns (vd add-member group chat phase 3).
