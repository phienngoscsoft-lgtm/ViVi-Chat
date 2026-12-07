---

description: "Task list for feature 003 — Message Actions on DM (Zalo-aligned)"
---

# Tasks: Message Actions on DM

**Input**: Design documents from `/specs/003-message-actions/`

**Prerequisites**: [plan.md](./plan.md), [spec.md](./spec.md), [research.md](./research.md), [data-model.md](./data-model.md), [contracts/message-actions-api.yaml](./contracts/message-actions-api.yaml), [quickstart.md](./quickstart.md)

**Tests**: **BẮT BUỘC** — Spec FR-041 + SC-007 yêu cầu mọi endpoint mới có ≥ 1 IT happy + ≥ 1 nhánh lỗi (401/403/404/409 phù hợp). Pattern theo `PinControllerIT`, `ReactionControllerIT`.

**Organization**: Tasks gộp theo user story (7 US, mỗi US delivery độc lập). 3 US P1 = MVP. Setup + Foundational chia sẻ cho mọi US.

## Format: `[ID] [P?] [Story?] Description`

- **[P]**: Có thể chạy song song (khác file, không phụ thuộc task chưa xong).
- **[Story]**: `[US1]..[US7]` cho task thuộc user story; Setup / Foundational / Polish không có label.
- Mọi task có đường dẫn file cụ thể.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Đảm bảo branch + config sẵn sàng. Không có dependency npm/maven mới.

- [x] T001 Đảm bảo branch hiện tại là `003-message-actions` ✓. Files dirty từ feature 002 vẫn còn trên working tree — user sẽ tự tách commit khi PR (CLAUDE.md cấm auto-commit).
- [x] T002 [P] Đã thêm `mocktail: ^1.0.4` vào `chat_frontend/pubspec.yaml`; `flutter pub get` thành công.
- [x] T003 [P] Đã thêm nested record `MessageActions` (với `Bookmark`, `Forward`, `Hide`) trong `AppProperties.java` + cấu hình `app.message-actions.*` trong cả `application.yml` (dev) và `application-test.yml` (test).

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Schema DB + entity mở rộng + model FE — **mọi US đều phụ thuộc**. Phải xong toàn bộ Phase 2 trước khi bắt đầu US bất kỳ.

**⚠️ CRITICAL**: Phase 2 phải xong trước khi viết IT cho RecallControllerIT, BookmarkControllerIT, ForwardControllerIT, HideControllerIT (mọi IT cần schema đã migrate).

### Backend — Migrations (V5..V9)

- [x] T004 V5 migration đã tạo (recall + reply 5 cột + 2 partial index).
- [x] T005 [P] V6 migration đã tạo (forward 2 cột + 2 partial index).
- [x] T006 [P] V7 migration đã tạo (`message_bookmarks` + index).
- [x] T007 [P] V8 migration đã tạo (`user_message_hidden` PK composite).
- [x] T008 [P] V9 migration đã tạo (`message_forward_batches` + unique index idempotency).

### Backend — Entity mở rộng

- [x] T009 MessageEntity đã mở rộng 7 field + getter/setter; `isRecalled()`/`isForwarded()` helper.
- [x] T010 MessageRepository đã sửa: hai method `findHistoryHead/Before` đổi sang native query với anti-join `user_message_hidden`, nhận thêm `viewerId` + `limit` (int thay Pageable). Thêm `findAllByIdIn()` để load parent reply ref batch.
- [x] T011 **SKIP — không cần projection riêng**: entity đã đủ; FR-010 (text=null khi recalled) được enforce ở DTO mapping `DmDtos.MessagePayload.of()` (safeText logic). RecallService sẽ wipe text trong DB trực tiếp (Phase 4).

### Backend — DTO mở rộng

- [x] T012 DmDtos đã mở rộng: record `ReplyToRef`, MessagePayload thêm `isRecalled`/`isForwarded`/`isBookmarked`/`replyTo`. `SendMessageRequest` thêm `replyToMessageId`. DmService.toPayload đã update đầy đủ (safeText khi recalled, replyTo runtime, reactions=[] khi recalled). PinService gọi `.of()` đã update args. ApiException bổ sung `conflict(code,msg)`, `forbidden(code,msg)`, `notFound(code,msg)`.

### Frontend — Model + Repository hạ tầng

- [x] T013 [P] `chat_frontend/lib/data/models/message.dart` đã mở rộng: `isRecalled`, `isForwarded`, `isBookmarked`, `ReplyToRef? replyTo`. Text JSON cho phép null (fallback '').
- [x] T014 [P] `bookmark_entry.dart` đã tạo: `BookmarkEntry`, `OriginDmInfo`, `BookmarkPeer`, `BookmarkListPage`.
- [x] T015 [P] `forward_request.dart` đã tạo: `ForwardRequest`, `ForwardResponse`, `ForwardedMessageEntry`.

**Checkpoint Phase 2**: Schema migrate xanh (run `make backend` thấy Flyway apply 5 file), entity + DTO compile, FE model compile. US1..US7 có thể bắt đầu **song song** từ đây.

---

## Phase 3: User Story 1 — Trả lời có ngữ cảnh (Reply) (Priority: P1) 🎯 MVP

**Goal**: User chọn "Trả lời" trong context menu → composer hiện reply preview → gửi → tin mới có quote panel, cả hai phía thấy đồng bộ realtime và sau reload. Tin gốc recall → quote auto-update placeholder.

**Independent Test**: Theo [quickstart.md > 1a..1d](./quickstart.md). Bob reply tin của Alice "tin một" với text "đồng ý"; verify bubble Bob có quote "Alice • tin một"; Alice nhận realtime cùng quote; reload giữ nguyên; tin gốc recall → quote thành "Tin nhắn đã thu hồi".

### Tests — viết TRƯỚC implementation (TDD)

- [x] T016 [P] [US1] `DmControllerIT.Reply` nested class — **5/5 case xanh**: happy + replyTo response/history, ngoài DM → 404, đã recall → 409 REPLY_TO_RECALLED, snippet cắt 80, runtime evaluation isRecalled.
- [x] T017 [P] [US1] `reply_quote_test.dart` — **4/4 case xanh**: render quote panel, placeholder khi parent recall, recall override (quote ẩn), tap quote → callback fired.

### Implementation Backend — Reply

- [x] T018 [US1] `DmService.persistDmMessage` đã validate + snapshot reply ref (load parent, check `recalledAt IS NULL` → 409 REPLY_TO_RECALLED, cắt 80, set 4 cột) — làm sớm ở Phase 2.
- [x] T019 [US1] `SendMessageRequest.replyToMessageId` (max 40) — Phase 2.
- [x] T020 [US1] `DmController` không cần đổi: record `SendMessageRequest` mới có sẵn field; controller passthrough.
- [x] T021 [US1] `DmService.toPayload` populate `replyTo` với runtime `isRecalled` qua batch load `messageRepo.findAllByIdIn(parentIds)` (không N+1) — Phase 2.
- [x] T022 [US1] Bỏ projection riêng cho parent recall: native query trả entity đủ 4 cột; runtime evaluation tin gốc qua batch lookup trong service — IT US1 xác nhận đúng.

### Implementation Frontend — Reply

- [x] T023 [P] [US1] `ChatRepository.sendDm` đã nhận `replyToMessageId` (nullable) và truyền vào body.
- [x] T024 [US1] `chat_screen.dart._send()` đọc `interactions.replyToId` và truyền vào `sendDm(replyToMessageId: …)`; cancel reply sau khi gửi.
- [x] T025 [US1] `MessageBubble` thêm prop `replyTo`/`isRecalled`/`isForwarded`/`onTapQuote`; render `_ReplyQuotePanel` (border-left brand, senderName + snippet, italic placeholder khi parent recalled); recall override toàn bộ body bằng "Tin nhắn đã thu hồi" + icon `Icons.undo`.
- [x] T026 [US1] `chat_screen.dart` wire `onTapQuote: (parentId) => _scrollToMessage(items, parentId)`.
- [x] T027 [US1] `_buildReplyPreview` trong chat_screen: nếu parent message có `isRecalled=true` → tự `cancelReply()` + toast "Tin nhắn gốc đã thu hồi — đã huỷ trích dẫn" (defense mid-flight). Composer không gửi với reply ref invalid.
- [x] T028 [US1] `message_context_menu` ẩn action `reply` cả ở `_buildItems` (popup) và `_bottomSheetItems` (mobile) khi `message.isRecalled` — Round 2 Q5 (Zalo-aligned).

**Checkpoint US1**: Mọi test T016+T017 xanh. Quickstart 1a..1d pass. **MVP increment 1 demo-able.**

---

## Phase 4: User Story 2 — Thu hồi tin nhắn (Recall) (Priority: P1)

**Goal**: Sender bấm "Thu hồi" → cả 2 phía thấy placeholder "Tin nhắn đã thu hồi" realtime; reactions xoá hết; pin tự bỏ; bookmark giữ với placeholder.

**Independent Test**: Theo [quickstart.md > 2a..2f](./quickstart.md). Alice recall tin → bubble cả 2 phía thành placeholder; reactions biến mất; pin biến khỏi banner; recall idempotent; Bob recall tin Alice → 403; recall tin 6 tháng tuổi → vẫn được.

### Tests — viết TRƯỚC implementation

- [x] T029 [P] [US2] `RecallControllerIT` — **9/9 case xanh**: Happy 2 (recall + bất kỳ tuổi), Idempotent 1, Cascade 3 (reactions, pin + log event, không log thừa khi không có pin), Auth 3 (403 RECALL_FORBIDDEN, 404, 401).
- [x] T030 [P] [US2] `recall_bubble_test.dart` — **4/4 case xanh**: render placeholder + icon, quote panel ẩn khi recalled, forward label ẩn, comment giải thích reactions badge prop-driven.

### Implementation Backend — Recall

- [x] T031 [P] [US2] `MessageRecallDtos` — record `RecallResponse`, `RecalledEvent` (type=message.recalled), `PinUnpinnedByRecallEvent` (type=pin, action=unpinned, reason=recall).
- [x] T032 [US2] `RecallService.recall(callerId, messageId)` `@Transactional`: validate sender → 403, idempotent check `recalledAt != null` → return existing, wipe text+attachmentUrl + set recalledAt, cascade `reactionRepo.deleteAllByMessageId()`, auto-unpin + log pin event "auto-by-recall" + publish 2 event (pin + recalled). DI 6 dep. **Bookmark KHÔNG cascade** (FR-013b).
- [x] T033 [US2] `RecallController` endpoint `POST /api/chat/messages/{messageId}/recall` — passthrough đơn giản.
- [x] T032b [US2] Thêm `MessageReactionRepository.deleteAllByMessageId()` (`@Modifying` query) phục vụ cascade.

### Implementation Frontend — Recall

- [x] T034 [P] [US2] `ChatRepository.recallMessage(messageId)` POST + class `RecallResult(messageId, recalledAt)`.
- [x] T035 [US2] `ChatInteractionsNotifier.recall(messageId)`: gọi API, nếu pending reply trỏ tới tin vừa recall → tự cancel. Server-side đã idempotent nên không cần optimistic rollback.
- [x] T036 [US2] `message_context_menu`: action `recall` mở `AlertDialog` confirm "Thu hồi tin nhắn? Cả hai phía sẽ không xem được tin này nữa. Reactions và pin gắn với tin sẽ tự bị gỡ." → gọi `controller.recall()`; lỗi → toast.
- [x] T037 [US2] `message_bubble` placeholder + icon đã hoàn tất ở US1 (recall override toàn bộ body + forward label + quote panel). Widget test T030 verify.
- [x] T038 [US2] `centrifugo_service` parse `type=="message.recalled"` → `ChatRecalledEvent(messageId, recalledAt)`. Parse `type=="pin"` robust hơn: nếu thiếu `pinned`/`eventId`/`actorId` (case auto-by-recall) thì fallback default. `chat_screen._applyRecall()` thay bubble + cập nhật `replyTo.isRecalled=true` cho mọi reply con. `ChatMessage.copyWith()` + `ReplyToRef.copyWith()` extension được thêm để recycle update.
- [x] T039 [US2] Pin event auto-by-recall qua cùng pipeline `ChatPinEvent` đã có — chèn vào `_pinEvents` list tạo chip "đã bỏ ghim" trong timeline. Reason="recall" sẽ làm UI hiển thị nguyên nhân nếu cần (action='unpin' đủ với chip hiện tại).

**Checkpoint US2**: Mọi test T029+T030 xanh. Quickstart 2a..2f pass. **MVP increment 2 demo-able.**

---

## Phase 5: User Story 3 — Xoá chỉ ở phía tôi bền vững (Hide) (Priority: P1)

**Goal**: User hide tin → biến khỏi UI phía mình, persist xuyên session/thiết bị; peer không bị ảnh hưởng; không publish realtime; hỗ trợ batch ≤ 50.

**Independent Test**: Theo [quickstart.md > 3a..3c](./quickstart.md). Alice hide 2 tin → reload + đổi thiết bị vẫn ẩn; Bob vẫn thấy; batch hide 5 tin atomic.

### Tests — viết TRƯỚC implementation

- [x] T040 [P] [US3] `HideControllerIT` **9/9 xanh**: HideSingle 6 (happy + idempotent + cascade bookmark + ngoài DM 404 + tin không tồn tại 404 + 401) + HideBatch 3 (happy 5 tin, atomic fail, BATCH_TOO_LARGE).
- [x] T041 [P] [US3] `hide_for_me_test.dart` **5/5 xanh** — state test cho `ChatInteractionsNotifier.deleteForMe()` + `deleteSelectedForMe()`: optimistic add, rollback khi API fail, cascade local bookmark + reply, batch thoát selection, batch rollback giữ selection.

### Implementation Backend — Hide

- [x] T042 [P] [US3] `UserMessageHiddenEntity` + composite `Key(userId, messageId)` + `hiddenAt`.
- [x] T043 [P] [US3] `UserMessageHiddenRepository` extends `JpaRepository<..., Key>` + `existsByIdUserIdAndIdMessageId()` (Spring Data composite-key path), wrapper `existsByUserIdAndMessageId()`.
- [x] T044 [P] [US3] `HiddenDtos`: `HideBatchRequest(messageIds)` (@NotEmpty, không cứng @Size để giữ error code BATCH_TOO_LARGE từ service), `HideBatchResponse(hiddenCount)`.
- [x] T045 [US3] `HiddenMessageService` `@Transactional`: `hideSingle()` validate member, skip duplicate, cascade bookmark. `hideBatch()` validate size từ `AppProperties.hide.maxPerBatch` → throw `BATCH_TOO_LARGE`; load distinct + verify member của mọi conversation → 404 atomic nếu vi phạm; INSERT idempotent (skip nếu đã có); cascade bookmark cho toàn batch.
- [x] T046 [US3] `HiddenMessageController` 2 endpoint single (204) + batch (200). Validation `@Valid @NotEmpty messageIds`.
- [x] T047 [US3] Verify qua HideSingle IT — happy case xác nhận history sau hide không còn tin, peer vẫn thấy. **Pass**.
- [x] T048 [US3] `ConversationSummaryRepository` LATERAL subquery thêm `NOT EXISTS (SELECT 1 FROM user_message_hidden h WHERE h.user_id = :viewerId AND h.message_id = m.id)` — last message bị hide → fallback last-1; nếu không còn tin visible → conversation biến mất (INNER JOIN LATERAL).

### Implementation Frontend — Hide

- [x] T049 [P] [US3] `ChatRepository.hideForMe(messageId)` + `hideForMeBatch(ids)` (trả hiddenCount).
- [x] T050 [US3] `ChatInteractionsNotifier.deleteForMe()` + `deleteSelectedForMe()` đổi sang `Future<...>` async, optimistic + rollback (giống Pin/Reaction). Cascade local: bookmark, replyToId, selectionMode.
- [x] T051 [US3] `message_context_menu.deleteForMe` handler await + toast lỗi nếu fail. `chat_screen.SelectionActionBar.onDeleteForMe` await + show error/info phù hợp.
- [x] T052 [US3] **Không cần filter thêm ở chat_screen** — server đã filter qua `MessageRepository.findHistory()` (anti-join từ Phase 2), state `locallyDeletedIds` chỉ phục vụ optimistic UI ngay khi vừa nhấn "Xoá" (trước khi reload). Pattern hai lớp đảm bảo: reload → server không trả tin; chưa reload → FE tự ẩn.

**Checkpoint US3**: Mọi test T040+T041 xanh. Quickstart 3a..3c pass. **MVP increment 3 demo-able — full P1 set xong.**

---

## Phase 6: User Story 4 — Forward multi-recipient (Priority: P2)

**Goal**: Alice chọn 1..N tin → "Chia sẻ" → màn chọn 1..M recipient (tích kê DM gần đây + search user) → server tạo N×M tin mới với label "Đã chuyển tiếp"; idempotent theo `clientBatchId`; atomic.

**Independent Test**: Theo [quickstart.md > 4a..4f](./quickstart.md).

### Tests — viết TRƯỚC implementation

- [x] T053 [P] [US4] `ForwardControllerIT` **11/11 xanh**: Happy 2 (single, multi 3×2 = 6 tin), Idempotent 1 (retry cùng clientBatchId), Errors 7 (self-forward, recalled, batch 21 tin, batch 11 recipients, recipient not found atomic, ngoài DM 404, 401), AutoCreate 1 (DM mới với recipient chưa có hội thoại).
- [x] T054 [P] [US4] `forward_screen_test.dart` **2/2 xanh**: render với 1 hội thoại + source preview, tick recipient + nhấn Gửi gọi repo đúng args.

### Implementation Backend — Forward

- [x] T055 [P] [US4] `MessageForwardBatchEntity` đầy đủ 7 field (id, callerUserId, clientBatchId, createdAt, messagesCount, recipientsCount, responseJson).
- [x] T056 [P] [US4] `MessageForwardBatchRepository` + `findByCallerUserIdAndClientBatchId()` cho idempotency lookup.
- [x] T057 [P] [US4] `ForwardDtos`: `ForwardRequest` (@NotEmpty cả 2 list, không cứng @Size để giữ error code BATCH_TOO_LARGE từ service), `ForwardResponse`, `ForwardedMessageEntry`.
- [x] T058 [US4] `ForwardService.forward()` `@Transactional`: validate limits → BATCH_TOO_LARGE, idempotency lookup + Jackson deserialize cached response, validate recipients (distinct, self → SELF_FORWARD_NOT_ALLOWED, exists → RECIPIENT_NOT_FOUND), load messages atomic (recall → MESSAGE_RECALLED, ngoài DM → 404), getOrCreateDm cho mỗi recipient, insert N×M messages, publish per-channel, lưu batch + responseJson cho retry.
- [x] T059 [US4] `ForwardController` `POST /api/chat/messages/forward` passthrough.
- [x] T059b [US4] V10 migration sửa FK `message_forward_batches.caller_user_id` thêm `ON DELETE CASCADE` (regression — test class khác xoá users bị FK constraint chặn).

### Implementation Frontend — Forward

- [x] T060 [P] [US4] `ChatRepository.forward(ForwardRequest)` POST + deserialize `ForwardResponse`.
- [x] T061 [US4] `ForwardScreen` ConsumerStatefulWidget: AppBar "Chuyển tiếp đến" + nút "Gửi (N)" disable khi 0 recipient; source preview "N tin nhắn" với snippet; list hội thoại gần đây + ô search debounce 300ms với seq cancel; checkbox tick recipient; `clientBatchId = 'fwd-${microsecondsSinceEpoch}'`.
- [x] T062 [US4] `router.dart` thêm route `/forward` nhận `extra: List<ChatMessage>` (fallback const [] khi deep-link).
- [x] T063 [US4] `message_context_menu.share` → `context.push('/forward', extra: [message])`. `selection_action_bar` thêm nút "Chia sẻ" `Icons.shortcut` + callback `onForward`; chat_screen wire → push `/forward` với danh sách tin selected + `exitSelection` sau khi pop.
- [x] T064 [US4] `message_bubble` đã render nhãn "Đã chuyển tiếp" (italic 11sp xám, icon `Icons.shortcut`) khi `isForwarded=true && !isRecalled` — làm sớm trong US1.

**Checkpoint US4**: Mọi test T053+T054 xanh. Quickstart 4a..4f pass.

---

## Phase 7: User Story 5 — Bookmark cá nhân (Priority: P2)

**Goal**: User bookmark tin → icon star bật trên bubble, persist xuyên session; màn "Tin nhắn quan trọng" liệt kê tất cả bookmark cá nhân với DM gốc; cascade khi hide cùng tin.

**Independent Test**: Theo [quickstart.md > 5a..5e](./quickstart.md).

### Tests — viết TRƯỚC implementation

- [x] T065 [P] [US5] `BookmarkControllerIT` **12/12 xanh**: SetUnset 6 (set true, set false, idempotent, ngoài DM 404, limit 1000 → 409, 401); List 6 (empty, sort desc 2 DM, recall placeholder, pagination cursor, private không lộ Bob, 401).
- [x] T066 [P] [US5] `bookmarks_screen_test.dart` **3/3 xanh**: empty state, render 3 entry với recall placeholder, tap entry → push /chat.

### Implementation Backend — Bookmark

- [x] T067 [P] [US5] `MessageBookmarkEntity` + composite `Key(userId, messageId)` (đã tạo sớm ở Phase 5 cho cascade).
- [x] T068 [P] [US5] `MessageBookmarkRepository` + `countByIdUserId`, `findPage(userId, Pageable)`, `findPageBefore(userId, before, Pageable)` cho cursor pagination, `deleteAllByUserIdAndMessageIdIn` cho cascade hide, `findBookmarkedMessageIds(userId, ids)` cho bulk lookup ở history.
- [x] T069 [P] [US5] `BookmarkDtos`: `SetBookmarkRequest`, `BookmarkState`, `BookmarkEntryDto`, `OriginDmInfo`, `PeerInfo`, `BookmarkListResponse`.
- [x] T070 [US5] `BookmarkService` `@Transactional`:
  - `setBookmark(callerId, messageId, bookmarked)`: validate tin thuộc DM caller; nếu `bookmarked=true`: check count ≥ 1000 → throw `ApiException.conflict("BOOKMARK_LIMIT_REACHED")`; INSERT IGNORE; else DELETE.
  - `list(callerId, limit, before)`: query repo, join message + peer info; nếu message recalled → set text=null trong response.
- [x] T070 [US5] `setBookmark()` validate member → 404, idempotent skip nếu đã có, check `countByIdUserId >= 1000` → 409 BOOKMARK_LIMIT_REACHED. `list()` batch load message + conversation + peer info (3 query thay vì N+1), cursor pagination với +1 fetch để biết hasMore.
- [x] T071 [US5] `BookmarkController` `PUT /api/chat/messages/{id}/bookmark` + `GET /api/me/bookmarks?limit=&before=`. Bổ sung `ConversationMemberRepository.findByConversationId()` + `ConversationMemberEntity.getUserId()` convenience getter.

### Implementation Frontend — Bookmark

- [x] T072 [P] [US5] `ChatRepository.setBookmark()` + `listBookmarks({limit, before})` + `bookmarksProvider`. Class `BookmarkState` thêm vào `bookmark_entry.dart`.
- [x] T073 [US5] `ChatInteractionsNotifier.toggleBookmark()` đổi async, optimistic + rollback (giống Pin). Thêm `hydrateBookmarks()` để merge flag `isBookmarked` từ payload history.
- [x] T074 [US5] **Không thay đổi native query** — bulk lookup ở service layer `MessageBookmarkRepository.findBookmarkedMessageIds(userId, page_ids)` + truyền vào `toPayload`. Thay vì sửa SQL `EXISTS`, dùng 1 query batch trên page hiện tại. DTO `MessagePayload.isBookmarked` đã có (Phase 2). FE model `ChatMessage.isBookmarked` đã có (Phase 2).
- [x] T075 [P] [US5] `BookmarksScreen` ConsumerWidget: AppBar + back, `RefreshIndicator` pull-to-refresh, list item với avatar star + displayName + snippet (placeholder khi recalled) + relative time, tap → push `/chat/{peerId}` với extra=displayName.
- [x] T076 [US5] Router thêm `/bookmarks` → `BookmarksScreen`.
- [x] T077 [US5] Thay icon "Cloud của tôi" placeholder trong `nav_rail` thành `Icons.star_border` "Tin nhắn quan trọng" → `context.push('/bookmarks')`.

**Checkpoint US5**: Mọi test T065+T066 xanh. Quickstart 5a..5e pass.

---

## Phase 8: User Story 6 — Multi-select batch (Priority: P2)

**Goal**: Multi-select đã có UI sẵn (selection mode + action bar). Wire 2 action mới: batch Forward (mở /forward với extra=danh sách tin chọn), batch Hide (gọi API mới).

**Independent Test**: Theo [quickstart.md > 6a..6c](./quickstart.md).

### Tests

- [x] T078 [P] [US6] `selection_action_bar_test.dart` **2/2 xanh**: count=0 → 3 button disabled; count=3 → enable + tap exit/forward/delete gọi đúng callback.

### Implementation Frontend — Wire batch

- [x] T079 [US6] `selection_action_bar` đã có nút "Chia sẻ" `Icons.shortcut` + callback `onForward` (làm sớm ở US4 Phase 6).
- [x] T080 [US6] `chat_screen` đã wire `onForward` push `/forward` + `exitSelection` sau khi pop (làm sớm ở US4 Phase 6).
- [x] T081 [US6] Selection bar **không có action recall** ngay từ đầu → không cần ẩn. Theo FR-037 chỉ cần render action phù hợp với tập đã chọn → Copy/Forward/Hide đều áp dụng được cho mọi mix (peer + me). Recall không xuất hiện trong batch UI.

**Checkpoint US6**: Test T078 xanh. Quickstart 6a..6c pass. (Backend tasks không cần thêm — đã reuse Forward + Hide endpoint từ US3/US4.)

---

## Phase 9: User Story 7 — Submenu "Tuỳ chọn khác" (Priority: P3)

**Goal**: Tap "Tuỳ chọn khác" → submenu 2 stub item theo Zalo ("Lưu cloud của tôi", "Đọc thành tiếng"); tap → toast "đang phát triển".

**Independent Test**: Theo [quickstart.md > 7](./quickstart.md).

### Implementation Frontend

- [x] T082 [P] [US7] `_showMoreSubmenu` thay handler `MessageMenuAction.more`: bottom-sheet phụ với 2 stub "Lưu cloud của tôi" (icon `Icons.cloud_outlined`) và "Đọc thành tiếng" (icon `Icons.volume_up_outlined`); tap mỗi item → toast "đang phát triển".

**Checkpoint US7**: Quickstart 7 pass.

---

## Phase 10: Polish & Cross-Cutting Concerns

**Purpose**: Tài liệu, smoke test toàn cục, regression, commit.

- [x] T083 [P] `docs-app-chat/api.md` đã thêm section "Message Actions (feature 003)" với 6 endpoint (send mở rộng reply / recall / forward / bookmark PUT + list / hide single + batch) + table realtime events mới.
- [x] T084 [P] `docs-app-chat/roadmap.md` đã tick GĐ 2 hoàn tất Message Actions với 7 bullet con (reply / recall / forward / bookmark / hide / multi-select / submenu).
- [x] T085 **Backend `mvn -o test` 139/139 xanh** (5 IT class mới: RecallControllerIT 9, HideControllerIT 9, ForwardControllerIT 11, BookmarkControllerIT 12 + regression DmControllerIT/PinControllerIT/ReactionControllerIT/ConversationsControllerIT/AuthControllerIT/UserSearchControllerIT/Auth* không vỡ).
- [x] T086 **Frontend `flutter test` 48/48 xanh** (8 widget test mới: reply_quote 4, recall_bubble 4, hide_for_me 5, forward_screen 2, bookmarks_screen 3, selection_action_bar 2 + regression).
- [ ] T087 **DEFERRED** — Quickstart thủ công cần user tự chạy trên local. Tôi đã viết đầy đủ kịch bản trong [quickstart.md](./quickstart.md) mục 1..7 + DoD checklist; user thực thi khi merge.
- [x] T088 `dart format chat_frontend/` đã chạy — 12 file changed (do thêm code mới).
- [ ] T089 **DEFERRED** — Commit + PR là quyết định của user (CLAUDE.md cấm auto-commit). Working tree dirty trộn 002 + 003 + bug fixes; user tự tách commit khi PR.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Phase 1 Setup** (T001..T003): không phụ thuộc; chạy đầu tiên.
- **Phase 2 Foundational** (T004..T015): phụ thuộc Phase 1. **Phải xong toàn bộ** trước khi sang Phase 3+.
- **Phase 3 US1 Reply**: bắt đầu sau Phase 2.
- **Phase 4 US2 Recall**: bắt đầu sau Phase 2. **Độc lập US1**.
- **Phase 5 US3 Hide**: bắt đầu sau Phase 2. **Độc lập US1, US2**.
- **Phase 6 US4 Forward**: bắt đầu sau Phase 2. **Độc lập US1, US2, US3**.
- **Phase 7 US5 Bookmark**: bắt đầu sau Phase 2. **Độc lập tất cả khác**.
- **Phase 8 US6 Multi-select batch**: phụ thuộc **US3 (T050) + US4 (T061)** vì wire UI batch dùng API của 2 story đó.
- **Phase 9 US7 Submenu**: độc lập tất cả khác (chỉ FE stub).
- **Phase 10 Polish** (T083..T089): sau khi tất cả US xong.

### Story-level Dependencies

- US1..US5, US7 **độc lập** về backend/UI. Có thể giao 5 dev khác nhau làm cùng lúc sau khi Phase 2 xong.
- US6 phụ thuộc US3+US4 vì wire UI dùng API.

### Within Each User Story

- **Tests-first**: mỗi US, viết test (T016/T029/T040/T053/T065/T078) trước, chạy phải FAIL → rồi implement → chạy phải PASS.
- **Models → Repository → Service → Controller**: thứ tự backend cố định. Frontend: model → repository → state notifier → screen → router.

### Parallel Opportunities (đợt 1 — sau Phase 2 xong)

- US1, US2, US3, US4, US5, US7 chạy song song trên 6 branch dev khác nhau (hoặc 6 dev session).
- Trong Phase 2: T005..T008 song song (4 migration không phụ thuộc). T013..T015 song song (3 file FE model khác nhau). T016, T029, T040, T053, T065 song song (5 test file backend khác nhau).

---

## Parallel Example: Foundational + 3 US P1 (MVP)

```bash
# Đợt Phase 2 — chạy song song:
T005 [P] V6 migration
T006 [P] V7 migration
T007 [P] V8 migration
T008 [P] V9 migration
# T009 chờ T004 (cùng sửa MessageEntity), T010/T011 chờ T009/T010.
T013 [P] FE message.dart
T014 [P] FE bookmark_entry.dart
T015 [P] FE forward_request.dart

# Đợt MVP — sau Phase 2 — chạy 3 US P1 song song:
Dev A — US1 Reply: T016 → T018→T022 (BE), T017 → T023→T028 (FE)
Dev B — US2 Recall: T029 → T031→T033 (BE), T030 → T034→T039 (FE)
Dev C — US3 Hide: T040 → T042→T048 (BE), T041 → T049→T052 (FE)
```

---

## Implementation Strategy

### MVP First (US1 + US2 + US3 = 3 P1)

1. Phase 1 Setup → 3 task.
2. Phase 2 Foundational → 12 task.
3. Phase 3+4+5 (3 P1 song song) → mỗi US 6–13 task.
4. **STOP & VALIDATE**: chạy `mvn -o test` + `flutter test` + quickstart 1a..3c. Xanh → commit & demo MVP "reply + recall + hide persist".

### Incremental Delivery (commit theo Conventional Commits)

1. Setup + Foundational → 2 commit: `chore(config): add MessageActionsProperties` + `feat(db): V5..V9 migration cho recall/forward/bookmark/hide`.
2. US1 → `feat(reply): mở rộng sendDm với replyToMessageId + UI quote panel` + `test(reply): IT + widget test`.
3. US2 → `feat(recall): POST /api/chat/messages/:id/recall + cascade reactions/pin + realtime` + `test(recall): IT cascade + idempotent`.
4. US3 → `feat(hide): persist delete-for-me single + batch + filter history` + `test(hide): IT + cascade bookmark`.
5. US4 → `feat(forward): POST /api/chat/messages/forward multi-recipient atomic + UI ForwardScreen` + `test(forward): IT idempotent + atomic`.
6. US5 → `feat(bookmark): PUT bookmark + GET /api/me/bookmarks + UI BookmarksScreen` + `test(bookmark): IT limit + pagination`.
7. US6 → `feat(chat): wire multi-select batch forward + hide`.
8. US7 → `feat(chat): submenu Tuỳ chọn khác với 2 stub (Lưu cloud, Đọc thành tiếng)`.
9. Polish → `docs(api): user-search + conversations + message-actions` và `docs(roadmap): tick GĐ 2`.

### Parallel Team (nếu nhiều người)

- Dev A: Phase 1 + Phase 2 → US1 Reply (T016..T028).
- Dev B (sau T015): US2 Recall (T029..T039).
- Dev C (sau T010): US3 Hide (T040..T052).
- Dev D (sau T015): US4 Forward (T053..T064).
- Dev E (sau T015): US5 Bookmark (T065..T077).
- Dev F (sau US3 + US4): US6 Multi-select (T078..T081).
- Bất kỳ ai: US7 Submenu (T082).
- Tất cả: Polish T083..T089.

---

## Notes

- Mọi test backend tuân thủ quy ước CLAUDE.md: `@Nested` + `@DisplayName` tiếng Việt mô tả hành vi nghiệp vụ, tên method `should<Behavior>_when<Condition>` hoặc `<action>_<condition>_<expected>`, AAA structure.
- **KHÔNG commit cùng commit với các file dirty từ feature 002** (nếu vẫn còn trên branch); checkout 002 trước, commit/PR riêng, rồi merge xuống 003 — hoặc cherry-pick.
- Pattern `ApiException` + `ApiError` JSON envelope đã có sẵn ở `chat-backend/src/main/java/com/example/chat/common/`. Mọi 4xx mới phải dùng cùng pattern, KHÔNG trả response shape khác.
- Trước khi đẩy `feat/...` commit: chạy `dart format chat_frontend/` để tránh diff format ngoài chủ ý.
- IT pattern: `@SpringBootTest` + `@AutoConfigureMockMvc` + `@ActiveProfiles("test")` + `@Testcontainers` + `@MockBean CentrifugoClient` + `@BeforeEach clean DB` — copy từ `PinControllerIT.java`.
- Khi sửa `MessageRepository.findHistory()` (T010) đảm bảo viewerId thực sự được truyền từ `DmService.history()` — verify regression `DmControllerIT.History` vẫn xanh.
- Race condition khi 2 dev cùng sửa `MessageEntity` (T009) và `MessageRepository` (T010): T009 phải merge trước T010.
