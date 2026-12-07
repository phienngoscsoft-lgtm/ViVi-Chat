---
description: "Task list — Feature 014 Group Chat"
---

# Tasks: Group Chat (Nhóm trò chuyện)

**Input**: Design documents từ `/specs/014-group-chat/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/rooms-api.yaml](contracts/rooms-api.yaml), [quickstart.md](quickstart.md).

**Tests**: BẮT BUỘC theo CLAUDE.md gate G7 — mỗi endpoint công khai có ≥1 IT (happy + ≥1 error). Refactor `MessageService` cần unit + IT regression. Frontend ≥4 widget/provider test.

**Organization**: Task gộp theo user story; cùng story có thể chạy song song khi `[P]` (file khác nhau).

## Format: `[ID] [P?] [Story?] Description`

- **[P]**: parallelizable (file khác nhau, không phụ thuộc nhau).
- **[Story]**: thuộc user story nào (US1..US4). Setup/Foundational/Polish KHÔNG có Story label.

## Path conventions

- Backend: `chat-backend/src/main/java/com/example/chat/...` + `chat-backend/src/test/java/...`
- Frontend: `chat_frontend/lib/...` + `chat_frontend/test/...`
- Migration: `chat-backend/src/main/resources/db/migration/`

---

## Phase 1: Setup

Không có setup mới — repo đã có Maven, Flyway, Flutter, Riverpod, go_router, Centrifugo từ feature 001-013.

---

## Phase 2: Foundational (Blocking prerequisites)

**Purpose**: Schema mới + refactor MessageService lõi + provider skeleton dùng chung cho 4 user story. KHÔNG có US nào bắt đầu trước khi Phase 2 xong.

> **Schema deviation note**: Phát hiện khi implement — `conversations.name` + `created_by` đã có từ V1; `conversation_members.role` + `joined_at` cũng đã có từ V1 (role values: chữ thường `'admin'`/`'member'`). ID dùng `varchar(40)` không phải BIGINT. → V17 chỉ thêm 3 cột mới; **V18 KHÔNG cần** (T002 N/A). Adapt entity/DTO theo schema thực tế.

- [x] T001 Tạo migration `chat-backend/src/main/resources/db/migration/V17__room_metadata.sql` — ALTER TABLE `conversations` thêm 3 cột `avatar_url`, `client_room_id`, `deleted_at` + partial unique index `idx_conversations_client_room_id` + index `idx_conversations_active` + index `idx_conv_members_room_joined` (cho auto-promote). Schema deviation: `name` + `created_by` đã có ở V1.
- [x] ~~T002~~ V18 KHÔNG cần — `conversation_members.role` (varchar 16) + `joined_at` đã tồn tại từ V1 với DEFAULT `'member'`/`now()`. Reuse trực tiếp.
- [x] T003 Sửa `chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationEntity.java`: thêm field `avatarUrl`, `clientRoomId`, `deletedAt` (3 cột mới ở V17) + constants `TYPE_DM`/`TYPE_ROOM` + helper `isRoom()`, `isDm()`, `isActive()`, `isSoftDeleted()`. `name`/`createdBy` đã có sẵn.
- [x] T004 [P] Sửa `chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationMemberEntity.java`: thêm constants `ROLE_ADMIN`/`ROLE_MEMBER` (chữ thường khớp DB) + helper `isAdmin()` + setter `setRole`. `role`/`joinedAt` đã có sẵn.
- [x] T005 Tạo `MessageService.java` (chat/message/) — extract logic persist + buildPayload từ DmService. Public method: `persist(conversationId, senderId, request)` → Persisted(MessageEntity, parent), `buildPayload(entity, viewerId, to, reactions, parent, isBookmarked)` → MessagePayload. Stateless, không verify membership (caller verify).
- [x] T006 Sửa `DmService.sendDm`: delegate `persistDmMessage` → gọi `messageService.persist` + `toPayload` → gọi `messageService.buildPayload`. Giữ logic resolve DM conversation. 36 IT DM+Room cùng pass.
- [ ] T007 [P] Tạo route mới trong `chat_frontend/lib/core/router.dart`: thêm path `/rooms/new` → `CreateRoomScreen` (sẽ tạo ở T024) và `/rooms/:roomId/members` → `RoomMembersScreen` (T039). Hỗ trợ query param `seedPeerId` cho `/rooms/new`.
- [ ] T008 [P] Tạo Riverpod provider skeleton `chat_frontend/lib/features/chat/room/room_state.dart`: `createRoomControllerProvider` (AsyncNotifierProvider), `roomInfoProvider.family(int)` (FutureProvider.autoDispose), `roomMembersProvider.family(int)` (FutureProvider.autoDispose), `selectedMembersProvider` (StateProvider<Set<int>>) — rỗng, implement ở các US.
- [ ] T009 [P] Tạo model `chat_frontend/lib/data/models/room.dart`: class `Room` (id, name, avatarUrl, memberCount, createdBy, createdAt, myRole) + class `RoomMember` (userId, username, displayName, avatarUrl, role, joinedAt) + factory `.fromJson`.

**Checkpoint**: Foundation ready — schema V17/V18, entity mapping, MessageService lõi extract sạch (DmService IT pass regression), route + provider + model skeleton. US1-US4 có thể bắt đầu song song.

---

## Phase 3: User Story 1 — Tạo nhóm và chat cơ bản (MVP — P1)

**Goal**: User tạo được nhóm 3-100 thành viên với tên (optional), gửi/nhận tin nhắn realtime trong nhóm với cluster avatar+tên sender đầu cụm.

**Independent test**: Quickstart §1 — Alice tạo nhóm với Bob+Carol, gửi "xin chào" → B/C nhận realtime <2s với avatar+tên Alice.

### Backend — Tạo nhóm

- [x] T010 [P] [US1] Tạo `chat-backend/src/main/java/com/example/chat/chat/room/RoomDtos.java` với 6 record: `CreateRoomRequest`, `UpdateRoomRequest`, `AddMembersRequest`, `ChangeRoleRequest`, `RoomDto`, `RoomMemberDto`. Adapt theo schema thực tế (id String, role values chữ thường).
- [x] T011 [US1] Tạo `RoomService.java`: `createRoom` (validate 3-100, idempotency clientRoomId+creator, auto-gen name từ displayName, transaction insert + publish room.joined fire-and-forget), `getRoom`, `listMembers` (sort admin trước, joined_at ASC).
- [x] T012 [US1] Tạo `RoomController.java`: `POST /api/rooms`, `GET /api/rooms/{id}`, `GET /api/rooms/{id}/members`.
- [x] T013 [US1] Tạo IT `RoomControllerIT.java` với `@Nested` × 3 (CreateRoom 5 case, GetRoom 4 case, ListMembers 2 case) — 11 test pass.

### Backend — Gửi/nhận tin trong nhóm

- [x] T014 [US1] Tạo `RoomMessageController.java` (POST/GET /api/rooms/{roomId}/messages) + mở rộng `RoomService.sendMessage`/`history` + `ChannelNames.room(id)`. Publish kênh `chat:room:{id}` qua Centrifugo, trigger link preview async (reuse feature 017).
- [ ] T015 (DEFERRED) Subscribe-token per-channel verify membership — để dành Giai đoạn 5 hardening. App-level verify đã đủ ở mọi endpoint room.
- [x] T016 [US1] Tạo IT `RoomMessageControllerIT.java` — 8 test PASS với @Nested × 2 (SendMessage 5 case: text+URL extract, non-member 403, idempotent clientMessageId, soft-deleted 404, empty body 400; History 3 case: DESC order, non-member 403, before cursor). @MockBean CentrifugoClient.

### Backend — Subscribe token

- [ ] T017 (DEFERRED) Phụ thuộc T015. Khi implement subscribe-token sẽ làm.

### Frontend — Tạo nhóm

- [ ] T018 [US1] Mở rộng `chat_frontend/lib/data/chat_repository.dart` 3 method: `Future<Room> createRoom({String? name, required List<int> memberIds, String? clientRoomId})`, `Future<Room> getRoom(int id)`, `Future<List<RoomMember>> listRoomMembers(int id)`. Reuse `apiClient` (auth interceptor).
- [ ] T019 [P] [US1] Implement `createRoomControllerProvider` trong `chat_frontend/lib/features/chat/room/room_state.dart`: AsyncNotifier với state {loading, success(Room), error(String)}, action `submit({name?, memberIds, clientRoomId?})` gọi `repo.createRoom` + `ref.invalidate(conversationsProvider)`.
- [ ] T020 [P] [US1] Tạo widget `chat_frontend/lib/features/chat/room/widgets/member_picker.dart`: multi-select danh sách bạn — reuse `UserSearchPane` (feature 012) với mode `multiSelect=true`, hiển thị chips các user đã chọn ở top, tap chip để remove.
- [ ] T021 [P] [US1] Tạo widget `chat_frontend/lib/features/chat/room/widgets/room_avatar.dart`: render avatar nhóm — nếu `avatarUrl != null` dùng CachedNetworkImage; nếu null → placeholder: vòng tròn nền màu deterministic theo `roomId % palette.length` + icon `Icons.group` hoặc 2 chữ cái đầu của tên nhóm.
- [ ] T022 [P] [US1] Tạo widget `chat_frontend/lib/features/chat/room/widgets/role_badge.dart`: badge nhỏ "Quản trị" với background `brandBlue.withValues(alpha:0.12)` + text brandBlue, hoặc ẩn nếu role=MEMBER.
- [ ] T023 [P] [US1] Tạo widget `chat_frontend/lib/features/chat/room/widgets/room_member_tile.dart`: ListTile với leading AvatarWithPresence, title displayName + RoleBadge inline, subtitle @username, trailing optional callback (admin menu).
- [ ] T024 [US1] Tạo screen `chat_frontend/lib/features/chat/room/create_room_screen.dart`: AppBar "Tạo nhóm" + nút back; body Column [TextField tên nhóm (optional, hint "Đặt tên nhóm (tùy chọn)") + MemberPicker với seedPeerId từ query param]; footer FloatingActionButton "Tạo" (disabled khi < 2 member). Tap "Tạo" → gọi `createRoomController.submit` (sinh `clientRoomId` UUID); success → `context.go('/chat/${room.id}')`; error → AppToast.
- [ ] T025 [US1] Wire entry point: sửa `chat_frontend/lib/features/chat/info/widgets/info_quick_actions.dart` — nút "Tạo nhóm" trong DM info: thay toast "Sắp ra mắt" bằng `context.push('/rooms/new?seedPeerId=${peer.id}')`. Khi conversation type=ROOM, hide hoặc thay thế bằng "Thêm thành viên" (sẽ implement T036).
- [ ] T026 [US1] Thêm entry point thứ 2: `chat_frontend/lib/features/chat/conversations_screen.dart` — thêm FloatingActionButton "+" (hoặc menu PopupMenuButton trên AppBar) với option "Tạo nhóm" → push `/rooms/new` (không seed).

### Frontend — Chat trong nhóm

- [ ] T027 [US1] Mở rộng `ChatRepository` 2 method: `Future<Message> sendRoomMessage(int roomId, MessageDraft draft)`, `Future<List<Message>> listRoomMessages(int roomId, {DateTime? before, int limit})`. Tái sử dụng `MessageDraft` (đã có ở feature 008+).
- [ ] T028 [US1] Sửa `chat_frontend/lib/features/chat/chat_screen.dart`: branch `conversation.type`:
  - DM (giữ nguyên): subscribe `chat:dm:{a}_{b}`, header peer info.
  - ROOM: subscribe `chat:room:{roomId}`, header `RoomAvatar + room.name + "${memberCount} thành viên"`.
  - Send: nếu ROOM gọi `repo.sendRoomMessage`, nếu DM gọi `repo.sendDm`.
  - Subscribe-token gọi `/api/centrifugo/token?channel=chat:room:<id>` cho ROOM.
- [ ] T029 [US1] Sửa `chat_frontend/lib/features/chat/widgets/message_bubble.dart`: thêm prop `bool showSenderInfo` + `UserSummary? sender` — khi true (ROOM context + đầu cụm + không phải tin của caller), render avatar nhỏ + tên sender phía trên bubble. Cluster theo time-gap 5 phút + same senderId.
- [ ] T030 [US1] Sửa `chat_frontend/lib/features/chat/widgets/chat_header.dart`: thêm builder branch ROOM: title=room.name (hoặc fallback "Nhóm chat"), subtitle="${memberCount} thành viên", leading=`RoomAvatar`. DM giữ nguyên.

### Frontend — Test US1

- [ ] T031 [P] [US1] Tạo `chat_frontend/test/features/chat/room/create_room_screen_test.dart`: 4 case — (1) render với seedPeerId pre-select, (2) submit disabled khi <2 member, (3) submit gọi controller với đúng params + clientRoomId UUID format, (4) error path hiển thị AppToast.
- [ ] T032 [P] [US1] Tạo `chat_frontend/test/features/chat/room/room_state_test.dart`: provider test cho `createRoomControllerProvider` — mock repo, verify submit chuyển state loading→success→invalidate(conversationsProvider).

**Checkpoint**: US1 hoàn tất — MVP sống. Tạo được nhóm, chat realtime, cluster sender info hiển thị đúng. Có thể demo end-to-end.

---

## Phase 4: User Story 2 — Quản lý thành viên (P2)

**Goal**: Admin thực hiện được mọi thao tác đặc quyền (add/kick member, đổi role, đổi tên/avatar nhóm, xoá nhóm). Member tự rời nhóm. Auto-promote admin cuối.

**Independent test**: Quickstart §3 — Alice add Dave, kick Carol, promote Bob, đổi tên, rời nhóm (auto-promote), xoá nhóm.

### Backend — Add/Kick/Role

- [ ] T033 [US2] Mở rộng `RoomService.java` 4 method: `addMembers(callerId, roomId, AddMembersRequest)` (admin-only, check 100 max), `kickMember(callerId, roomId, targetUserId)` (admin-only, reject self-kick), `changeRole(callerId, roomId, targetUserId, ChangeRoleRequest)` (admin-only, reject demote chính mình nếu admin cuối), `updateRoom(callerId, roomId, UpdateRoomRequest)` (admin-only). Mỗi thao tác publish event tương ứng (`room.member_added`, `room.member_removed` reason=kicked, `room.member_role_changed`, `room.updated`) lên kênh `chat:room:{id}`.
- [ ] T034 [US2] Tạo `chat-backend/src/main/java/com/example/chat/chat/room/RoomMemberController.java`: 3 endpoint `GET /api/rooms/{id}/members` (any member), `POST /api/rooms/{id}/members` (admin), `DELETE /api/rooms/{id}/members/{userId}` (admin), `PUT /api/rooms/{id}/members/{userId}/role` (admin). Verify role caller trước thao tác đặc quyền.
- [ ] T035 [US2] Mở rộng `RoomController.java` 2 endpoint: `GET /api/rooms/{id}` (any member), `PUT /api/rooms/{id}` (admin — update name/avatar), `DELETE /api/rooms/{id}` (admin — soft-delete: set `deleted_at=now()` + publish `room.deleted`).

### Backend — Leave & auto-promote

- [ ] T036 [US2] Mở rộng `RoomService.java` method `leaveRoom(callerId, roomId)`: transaction (1) load role caller; (2) nếu caller là admin VÀ là admin DUY NHẤT VÀ còn ≥ 2 thành viên → SELECT thành viên cũ nhất chưa-admin ORDER BY joined_at ASC LIMIT 1 → UPDATE role='ADMIN' (publish `room.member_role_changed`); (3) DELETE caller khỏi `conversation_members`; (4) nếu remaining members = 0 → soft-delete nhóm; (5) publish `room.member_removed` reason=left lên kênh + `room.kicked` qua `system:<callerId>` (chỉ khi caller tự rời thì cũng gửi confirm tới caller). Endpoint: `POST /api/rooms/{id}/leave`.

### Backend — Tests

- [ ] T037 [US2] Tạo IT `chat-backend/src/test/java/com/example/chat/chat/room/RoomMemberControllerIT.java` với `@Nested`: (1) "Admin add member → 200 + member trong DB + event publish + sent system:<newId> room.joined", (2) "Add member trùng → 400 MEMBER_ALREADY_EXISTS (hoặc 200 idempotent — chốt 1)", (3) "Add member vượt 100 → 400 MEMBER_LIMIT_EXCEEDED", (4) "Non-admin add → 403", (5) "Admin kick member → 204 + DELETE row + event publish", (6) "Self-kick → 400 SELF_KICK_FORBIDDEN", (7) "Admin promote MEMBER → ADMIN, demote ADMIN → MEMBER", (8) "Admin demote chính mình khi là admin cuối → 400 LAST_ADMIN_PROTECTED", (9) "Non-admin change role → 403", (10) "GET members trả list đúng role + joinedAt", (11) "Non-member GET → 403".
- [ ] T038 [US2] Mở rộng `RoomControllerIT.java` (file đã tạo ở T013) thêm `@Nested`: (1) "Admin update name → 200 + event publish", (2) "Admin update avatarUrl → 200", (3) "Non-admin update → 403", (4) "Admin delete nhóm → 204 + soft-delete + event publish + nhóm biến mất khỏi GET /api/conversations cho mọi member", (5) "Member leave → 204 + DELETE row", (6) "Admin cuối leave + còn ≥2 thành viên → auto-promote cũ nhất → 204", (7) "Admin leave khi là người cuối → 204 + nhóm soft-delete".

### Frontend — Members screen

- [ ] T039 [US2] Tạo screen `chat_frontend/lib/features/chat/room/room_members_screen.dart`: AppBar "Thành viên (N)" + nút back; body ListView các `RoomMemberTile`. Header có nút "+ Thêm" (chỉ hiện nếu caller là admin) → push modal `/rooms/${id}/members/add` (reuse member_picker với exclude existing members) → on confirm gọi `repo.addRoomMembers`. Admin tap row khác mình → bottom sheet {Promote/Demote, Kick}; tap chính mình → option Leave; member tap → chỉ xem.
- [ ] T040 [US2] Mở rộng `ChatRepository` 5 method: `addRoomMembers(int roomId, List<int> memberIds)`, `kickRoomMember(int roomId, int userId)`, `changeMemberRole(int roomId, int userId, String role)`, `updateRoom(int roomId, {String? name, String? avatarUrl})`, `deleteRoom(int roomId)`, `leaveRoom(int roomId)`.
- [ ] T041 [US2] Implement `roomMembersProvider.family(int)` trong `room_state.dart`: FutureProvider gọi `repo.listRoomMembers`; helpers `addMembers`, `kick`, `changeRole`, `leave` invalidate `roomMembersProvider` + `conversationsProvider`.
- [ ] T042 [US2] Sửa `chat_frontend/lib/services/centrifugo_service.dart`: parse 5 event mới — `room.member_added`, `room.member_removed`, `room.member_role_changed`, `room.updated`, `room.deleted` + 2 personal event `room.joined`, `room.kicked` qua kênh `system:<myId>`. Khi room.kicked / room.deleted → invalidate(conversationsProvider) + nếu đang mở chat → pop về list.

### Frontend — Test US2

- [ ] T043 [P] [US2] Tạo `chat_frontend/test/features/chat/room/room_members_screen_test.dart`: 4 case — (1) admin thấy nút "+ Thêm", member không thấy, (2) admin tap row khác → bottom sheet 2 option, (3) tap "Leave" → confirm dialog rồi gọi repo.leave, (4) live update khi member added/removed event đến (mock provider state).

**Checkpoint**: US2 hoàn tất — quản lý nhóm đầy đủ, audit thao tác admin qua event.

---

## Phase 5: User Story 3 — Info panel cho nhóm (P3)

**Goal**: Refactor ConversationInfoPanel để branch DM/ROOM. ROOM hiển thị header room info, section Thành viên (top 5), reuse Media/File/Link.

**Independent test**: Quickstart §4 — Alice mở info panel của nhóm → thấy đủ header + members + 3 section reuse.

### Backend — Info endpoint mở rộng

- [ ] T044 [US3] Sửa `chat-backend/src/main/java/com/example/chat/chat/conversation/info/ConversationInfoService.java` (đã có ở feature 013): nếu conversation.type=ROOM, trả `ConversationInfoDto` mở rộng với field `name`, `avatarUrl`, `memberCount`, `myRole`, `topMembers` (top 5 theo joined_at ASC) — KHÔNG còn field `peer`. Mở rộng `ConversationInfoDto` thêm field optional cho ROOM.
- [ ] T045 [US3] Mở rộng IT `ConversationInfoControllerIT.java` (file 013) thêm `@Nested` "Group room": (1) "Member xem info room → 200 + name + memberCount + topMembers list", (2) "Non-member → 403", (3) "Soft-deleted room → 404", (4) "Admin myRole=ADMIN, Member myRole=MEMBER".

### Frontend — Room info body

- [ ] T046 [P] [US3] Tạo widget `chat_frontend/lib/features/chat/info/widgets/room_info_body.dart`: render khi `info.type == 'ROOM'`. Cấu trúc:
  - `_RoomHeader`: RoomAvatar + room.name (admin tap icon edit ✏ → dialog đổi tên gọi `repo.updateRoom`) + "${memberCount} thành viên".
  - `_RoomQuickActions`: Row 4 nút (Mute / Pin / Thêm thành viên — admin only / Rời nhóm — đỏ). Reuse handler từ InfoQuickActions feature 013 cho Mute/Pin.
  - `_MembersSection`: InfoSection "Thành viên" với child là `Column` top 5 `RoomMemberTile` (không action) + chevron "Xem tất cả" → `context.push('/rooms/${conversationId}/members')`.
  - Reuse 3 InfoSection "Ảnh/Video", "File", "Link" (widget đã có) — pass `conversationId` thay vì peerId.
- [ ] T047 [US3] Sửa `chat_frontend/lib/features/chat/info/conversation_info_panel.dart`: branch `info.type` — `'DM'` → giữ logic cũ (InfoHeader + InfoQuickActions DM + sections); `'ROOM'` → render `RoomInfoBody`. Refactor common section logic ra helper nếu cần (KHÔNG over-engineer — duplicate nhỏ chấp nhận được).
- [ ] T048 [US3] Sửa `chat_frontend/lib/features/chat/info/widgets/info_quick_actions.dart`: cho DM giữ 3 nút cũ (Mute/Pin/CreateGroup wire T025); cho ROOM mới: 4 nút Mute/Pin/AddMember (admin only — disabled cho member, hiển thị tooltip "Chỉ admin")/LeaveRoom (đỏ). LeaveRoom tap → confirm dialog → gọi `repo.leaveRoom` → context.go('/').
- [ ] T049 [US3] Mở rộng `conversation_info_state.dart` (feature 013) bổ sung handle ROOM: `conversationInfoProvider` đã family theo conversationId → backend trả đủ data theo T044, FE không cần thêm provider.

### Frontend — Test US3

- [ ] T050 [P] [US3] Tạo `chat_frontend/test/features/chat/info/conversation_info_panel_room_test.dart`: 4 case — (1) ROOM render RoomInfoBody không phải DM body, (2) member không thấy nút "Thêm thành viên", (3) admin thấy icon edit cạnh tên, tap → dialog đổi tên, (4) tap "Xem tất cả" trên section Thành viên → push route đúng.

**Checkpoint**: US3 hoàn tất — info panel hoạt động cho cả DM lẫn ROOM.

---

## Phase 6: User Story 4 — Conversation list (P3)

**Goal**: ConversationTile branch DM/ROOM với avatar nhóm + tên nhóm + preview "<sender>: …".

**Independent test**: Quickstart §5 — list hiển thị nhóm đúng format, pin/mute hoạt động.

### Backend — List API mở rộng

- [ ] T051 [US4] Sửa `chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationsService.java` + `ConversationSummaryRepository.java`: mở rộng query list — JOIN `users u_sender` để lấy `last_message_sender_display_name`; nếu type=ROOM bổ sung `name`, `avatar_url`, `memberCount` (subquery COUNT). Filter `WHERE c.deleted_at IS NULL` để loại room soft-deleted.
- [ ] T052 [US4] Sửa `ConversationSummary` DTO (record) thêm field `name`, `avatarUrl`, `memberCount`, `lastMessageSenderDisplayName` — NULL cho DM hoặc lastSender là chính mình.
- [ ] T053 [US4] Mở rộng IT `ConversationsControllerIT` (đã có) thêm `@Nested` "ROOM in list": (1) "User có 1 DM + 1 ROOM → list trả cả 2 với type đúng", (2) "ROOM soft-deleted → không xuất hiện trong list", (3) "Tin cuối trong ROOM của user khác → preview có `lastMessageSenderDisplayName`", (4) "Pin ROOM lên đầu sort cùng DM pinned".

### Frontend — Tile branch type

- [ ] T054 [US4] Sửa `chat_frontend/lib/features/chat/widgets/conversation_tile.dart`: branch `conversation.type`:
  - DM (giữ nguyên): avatar peer + displayName + preview "Bạn: …" (caller là sender) hoặc "<preview>" (peer là sender).
  - ROOM: `RoomAvatar` + `conversation.name` (fallback "Nhóm chat" nếu name null) + preview "<lastMessageSenderDisplayName>: <preview>" (sender là người khác) hoặc "Bạn: <preview>" (caller).
- [ ] T055 [P] [US4] Sửa `chat_frontend/lib/data/models/conversation_summary.dart`: thêm field `String? name`, `String? avatarUrl`, `int? memberCount`, `String? lastMessageSenderDisplayName` + parse from JSON.

### Frontend — Test US4

- [ ] T056 [P] [US4] Tạo `chat_frontend/test/features/chat/widgets/conversation_tile_room_test.dart`: 3 case — (1) ROOM render RoomAvatar + name + sender prefix, (2) ROOM với lastSender là caller → "Bạn: …", (3) ROOM với name null → "Nhóm chat".

**Checkpoint**: US4 hoàn tất — UI list phân biệt DM/ROOM rõ, sort + pin + mute hoạt động.

---

## Phase 7: Polish & Cross-cutting

- [ ] T057 [P] Cập nhật `docs-app-chat/api.md`: thêm section "Group Chat (014)" với 11 endpoint mới (`POST/GET/PUT/DELETE /api/rooms`, `/leave`, `/members` CRUD + role, `/messages` send/list); ghi chú field mới của `GET /api/conversations` (name, avatarUrl, memberCount, lastMessageSenderDisplayName). Reuse format hiện có.
- [ ] T058 [P] Cập nhật `docs-app-chat/roadmap.md`: đánh dấu Giai đoạn 3 (Group chat) STARTED → Feature 014 done. Ghi rõ scope (private invite-only, 3-100 members, role admin/member, không mention/public/E2EE).
- [ ] T059 [P] Cập nhật `docs-app-chat/centrifugo-integration.md`: thêm bảng kênh `chat:room:{id}` với 5 event payloads + 2 system event `room.joined`/`room.kicked`. Lưu ý subscribe-token verify membership.
- [ ] T060 [P] Cập nhật `docs-app-chat/data-model.md` (nếu tồn tại): bổ sung delta V17/V18 trên `conversations` + `conversation_members`.
- [ ] T061 Chạy `cd chat-backend && ./mvnw verify` — toàn bộ IT mới của Room + IT regression DM phải xanh.
- [ ] T062 Chạy `cd chat_frontend && flutter test` — widget/provider test mới + regression cũ phải xanh.
- [ ] T063 Chạy `cd chat_frontend && dart format . && dart analyze` — sạch warning.
- [ ] T064 Smoke test thủ công theo [quickstart.md](quickstart.md) §1-§6: tạo nhóm, chat, quản lý thành viên, info panel, list, regression DM, performance check 100 thành viên. Đánh dấu pass/fail trong PR description.
- [ ] T065 [P] Verify Definition of Done theo CLAUDE.md: không commit `.env`, không log payload role/member changes (`grep -ri "log.*role\|log.*member" chat-backend/src/main/`); confirm 5 event Centrifugo có sample payload trong centrifugo-integration.md; test xanh; docs cập nhật.

**Checkpoint**: Feature 014 production-ready cho merge sang main.

---

## Dependencies giữa các phase

```text
Phase 2 (Foundational)
  └─► Phase 3 (US1 — MVP)
        ├─► Phase 4 (US2)
        ├─► Phase 5 (US3)
        └─► Phase 6 (US4)
              └─► Phase 7 (Polish)
```

US2/US3/US4 độc lập sau khi US1 xong — có thể chạy song song.

---

## Parallel execution examples

**Phase 2** (foundational):
- T001 (V17 migration) ‖ T002 (V18 migration) — file riêng.
- T003 (ConversationEntity) ‖ T004 (ConversationMemberEntity) — file riêng.
- T007 (router) ‖ T008 (room_state skeleton) ‖ T009 (Room model) — file riêng.

**Phase 3 (US1)**:
- T010 (Dtos) ‖ T020 (member_picker) ‖ T021 (room_avatar) ‖ T022 (role_badge) ‖ T023 (room_member_tile) — 5 file riêng, không phụ thuộc nhau.
- T031 ‖ T032 — 2 test file riêng.

**Phase 7**:
- T057 ‖ T058 ‖ T059 ‖ T060 — 4 file docs riêng.

---

## Definition of Done (Feature 014)

- [ ] Mỗi endpoint công khai có ≥1 IT (G7 CLAUDE.md).
- [ ] Migration V17 → V18 tuần tự, không break DM hiện có.
- [ ] Package theo nghiệp vụ (G2): `chat/room/`.
- [ ] FE feature module độc lập `features/chat/room/` (G4 hướng phụ thuộc 1 chiều).
- [ ] Không over-engineer: KHÔNG thêm interface "RoomStrategy", không pattern thừa (G5).
- [ ] Tests có DisplayName tiếng Việt + `@Nested` + AAA (CLAUDE.md "Test backend").
- [ ] Mọi task có format `- [ ] Txxx [P?] [USx?] mô tả + path`.
- [ ] `mvn verify` + `flutter test` + `dart analyze` xanh.
- [ ] Tài liệu chạm tới (api.md, roadmap.md, centrifugo-integration.md) cập nhật.
- [ ] Smoke test quickstart pass.
- [ ] Không secret / log nhạy cảm bị commit.

---

**Total tasks**: 65 (T001-T065).

**MVP scope**: US1 (T001-T032) = 32 tasks → đủ demo end-to-end. US2-US4 là tăng cường UX/quản lý — có thể ship sau.

**Suggested split commits**:
- `feat(014-foundation): MessageService refactor + V17/V18 migration` (Phase 2)
- `feat(014): tạo nhóm + chat trong nhóm` (US1)
- `feat(014): quản lý thành viên + admin actions` (US2)
- `feat(014): info panel nhóm` (US3)
- `feat(014): conversation list branch DM/ROOM` (US4)
- `docs(014): cập nhật api/roadmap/centrifugo` + polish (Phase 7)
