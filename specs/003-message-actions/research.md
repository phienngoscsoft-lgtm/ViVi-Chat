# Research: Message Actions on DM

**Feature**: 003-message-actions | **Date**: 2026-05-17 | **Plan**: [plan.md](./plan.md)

Phase 0 đầu ra — giải quyết unknowns kỹ thuật trước khi sang Phase 1.

Không có `[NEEDS CLARIFICATION]` còn lại sau khi spec đã chốt qua 2 vòng Clarifications. Phần dưới đây ghi lại **các quyết định kỹ thuật** đã chốt cho từng quan tâm.

---

## R1. Cascade khi recall (FR-013, FR-013a, FR-013b)

**Decision**: Service-layer cascade trong 1 transaction Spring `@Transactional`. `RecallService.recall(messageId, callerId)`:

1. Lock row `messages` (`SELECT ... FOR UPDATE`) — tránh race với reply mid-flight.
2. Validate `senderId == callerId`; nếu `recalledAt != null` → return idempotent response (không publish lại).
3. `UPDATE messages SET recalled_at=now(), text=NULL, attachment_url=NULL WHERE id=?` — clear nội dung ngay tại DB (FR-010).
4. `DELETE FROM message_reactions WHERE message_id=?` (FR-013).
5. `DELETE FROM message_pins WHERE message_id=?` + nếu có row → `INSERT INTO message_pin_events(..., action='unpin', meta='auto-by-recall')` (FR-013a).
6. Publish 2 event Centrifugo trên kênh `chat:dm:<dmKey>`:
   - `{type:"message.recalled", messageId, recalledAt}`
   - `{type:"pin", messageId, action:"unpinned", reason:"recall"}` (chỉ nếu trước đó có pin).

**Rationale**: Atomic ở mức transaction DB → nếu publish fail (do Centrifugo down), DB đã commit; client sẽ tự nhận state đúng khi reload (idempotent recall). Không dùng DB trigger vì giấu logic + khó test.

**Alternatives considered**:
- DB trigger `AFTER UPDATE OF recalled_at ON messages`: gọn DB nhưng ẩn cascade + khó debug + Flyway diff khó đọc → reject.
- Event-driven (Recall publish → consumer cascade): over-engineer cho scale hiện tại, thêm latency, race condition tiềm ẩn → reject.

---

## R2. Reply ref — denormalize vs join

**Decision**: Denormalize 5 cột vào `messages`:
- `reply_to_message_id varchar(40)` (FK với ON DELETE SET NULL — tin gốc bị xoá hard chỉ có thể qua migration, để an toàn).
- `reply_to_snippet varchar(80)` (đã cắt ≤ 80 ký tự tại thời điểm gửi).
- `reply_to_sender_name varchar(128)` (snapshot displayName tại thời điểm gửi — nếu sender đổi tên sau đó quote vẫn giữ tên cũ; theo Zalo).
- `reply_to_is_recalled boolean default false` — snapshot tại thời điểm gửi để init UI; runtime check qua join nhẹ với `messages.recalled_at`.

History query đã có sẵn, chỉ cần SELECT thêm 4 cột → 0 join thêm. Khi tin gốc bị recall sau đó, client nhận event `message.recalled` và tự cập nhật quote (re-render placeholder) — server KHÔNG update `reply_to_is_recalled` của các tin con (tránh fanout UPDATE N rows).

**Rationale**: Render quote là hot path (mọi history page). Denormalize 4 cột × ~50 tin/page = 200 cell extra — trade off chấp nhận được so với JOIN N+1 hoặc subquery LATERAL.

**Alternatives considered**:
- JOIN runtime với `messages` parent: latency tăng (~30% theo benchmark JOIN trên 50 rows trong Postgres), code query dài hơn → reject.
- Subquery LATERAL: tương tự JOIN, không lợi hơn → reject.
- Lưu full text tin gốc trong reply ref: vi phạm SC-005 (lộ nội dung sau khi recall) — reject.

---

## R3. Forward atomic multi-recipient (FR-022, FR-027, FR-027a)

**Decision**: 1 transaction `@Transactional(rollbackFor=Exception.class)` cho cả batch. Trong service:

```
ForwardService.forward(callerId, request):
  1. Validate request shape (max 20 messages, max 10 recipients, clientBatchId not null).
  2. SELECT message_forward_batches WHERE caller_user_id=? AND client_batch_id=?
     → nếu tìm thấy: trả lại JSON response cũ (idempotent).
  3. Load N messages → validate: all member of caller's DM (qua join conversation_members)?
     all not recalled? → fail nếu vi phạm → 409 MESSAGE_RECALLED hoặc 404.
  4. Validate recipients: M user ids → tồn tại? không trùng caller?
     → fail batch nếu ≥ 1 vi phạm.
  5. For each recipient r:
     a. find or create conversation (a, b) = sort([caller, r])
     b. for each message m: INSERT message với forwarded_from_message_id=m.id, forward_batch_id=batchId
  6. INSERT INTO message_forward_batches (id, caller_user_id, client_batch_id, created_at, response_json, ...).
  7. publish "message.created" với isForwarded=true trên mỗi channel chat:dm:<dmKey>.
  8. Return response.
```

UNIQUE INDEX `(caller_user_id, client_batch_id)` trên `message_forward_batches` để idempotent ở DB level (insert duplicate → SQLException → rollback → ngụ ý là client retry; service catch và SELECT lại để trả response cũ).

**Rationale**: Multi-recipient × multi-message = N×M inserts. Một transaction giữ atomicity đúng nghĩa FR-027a. UNIQUE INDEX + catch SQLException là pattern Postgres chuẩn cho idempotency.

**Alternatives considered**:
- Loop từng recipient với transaction riêng: vi phạm FR-027a (partial fail allowed) → reject.
- SAGA pattern với compensation: over-engineer, không cần với scope hiện tại → reject.
- Queue async (publish event, consumer xử lý): mất atomic from caller perspective + cần infra mới → reject.

---

## R4. Delete-for-me filter ở repository layer (FR-018)

**Decision**: Mọi query history viewer-specific phải LEFT JOIN với `user_message_hidden` và filter `umh.user_id IS NULL` cho caller. Cụ thể:

- `MessageRepository.findHistory(conversationId, viewerId, limit, before)` — JPQL hoặc native query với LEFT JOIN.
- `ConversationSummaryRepository.list(viewerId)` — đã có LATERAL JOIN cho last message; thêm filter `WHERE NOT EXISTS (SELECT 1 FROM user_message_hidden h WHERE h.user_id=:viewer AND h.message_id=last.id)` để skip conversation nếu tin cuối duy nhất đã bị hide (corner case: chỉ ẩn nếu sau hide không còn tin nào ⇒ logic phức tạp; **scope hiện tại: vẫn hiển thị conversation với last message của tin trước đó nếu có**).
- `BookmarkRepository.list(userId)` — filter join: bookmark + LEFT JOIN user_message_hidden trên (caller, message) → ẩn bookmark đã hide (theo FR-034).
- `PinRepository.listForDm(conversationId, viewerId)` — pin shared, KHÔNG ảnh hưởng bởi hide. (Caller vẫn thấy pin của tin đã hide → UI sẽ tự skip render nếu tin tương ứng vắng mặt trong messages list.)

**Rationale**: Filter ở repository tránh leak vào service layer (G2). Một mệnh đề `NOT EXISTS` thêm vào query đã có → ảnh hưởng EXPLAIN không đáng kể nếu có index `idx_user_message_hidden_user_message`.

**Alternatives considered**:
- Filter ở service (load full + filter Java): tốn IO + memory cho user có hide nhiều → reject.
- Soft column `hidden_for_user_ids text[]` trên messages: vi phạm 1NF, khó scale > 100 user/tin (không phải case hiện tại nhưng tránh) → reject.

---

## R5. Bookmark limit (FR-032)

**Decision**: Check tại service trước insert, dùng `COUNT(*) FROM message_bookmarks WHERE user_id=?` trong cùng transaction với INSERT. Nếu ≥ 1000 (configurable qua `app.message-actions.bookmark.max-per-user`) → throw `ApiException.conflict("BOOKMARK_LIMIT_REACHED", ...)`.

**Race condition note**: Theo phân tích, 2 request concurrent có thể cùng pass count check rồi cùng insert, vượt limit 1 row. Đây là edge case acceptable (user phải spam bookmark cực nhanh từ 2 tab). Nếu cần strict: dùng `LOCK TABLE message_bookmarks IN SHARE ROW EXCLUSIVE MODE` — quá heavy, reject.

**Rationale**: Đơn giản, đủ với scale cá nhân. Không dùng DB constraint vì hard-code số trong DB khó đổi qua config.

**Alternatives considered**:
- DB CHECK constraint với function count: Postgres không trực tiếp hỗ trợ; phải dùng trigger BEFORE INSERT → ẩn logic → reject.
- App-level cache count: thêm memcached layer chỉ cho 1 limit → reject.

---

## R6. UI render priority — recall vs reply quote vs forward label

**Decision**: Theo Zalo, một bubble có thể có cả 3 trạng thái. Thứ tự render từ trên xuống:

1. **Forward label** "Đã chuyển tiếp" (italic xám, 11sp) — chỉ nếu `isForwarded=true` và `isRecalled=false`.
2. **Reply quote** (panel xám với border-left + tên sender + snippet) — chỉ nếu `replyTo != null`. Nếu `replyTo.isRecalled=true` (runtime check), thay snippet bằng "Tin nhắn đã thu hồi".
3. **Bubble body**:
   - Nếu `isRecalled=true`: italic xám "Tin nhắn đã thu hồi" + icon 🔙. KHÔNG render forward label / reply quote (override).
   - Nếu không: render `text` như bình thường.

**Rationale**: Đúng UX Zalo. Recall override tất cả vì coi như tin "không tồn tại nội dung".

**Alternatives considered**:
- Render forward label cả khi recalled: lộ thông tin "đây từng là tin forward" — vi phạm tinh thần recall, reject.

---

## R7. Frontend state pattern cho bookmark/hide

**Decision**: Mở rộng `ChatInteractionsNotifier` thay vì tạo notifier riêng:

```dart
class ChatInteractionsNotifier extends StateNotifier<ChatInteractionsState> {
  // đã có: togglePin, toggleMyReaction, startReply, ...
  Future<void> toggleBookmark(String messageId) async {
    final previous = state.bookmarkedIds;
    final next = {...previous};
    final isAdding = !next.add(messageId);  // add returns true if added
    // optimistic
    state = state.copyWith(bookmarkedIds: next);
    try {
      if (isAdding) await _repo.deleteBookmark(messageId);
      else await _repo.createBookmark(messageId);
    } catch (e) {
      state = state.copyWith(bookmarkedIds: previous);
      rethrow;
    }
  }

  Future<void> hideForMe(List<String> messageIds) async { ... }
  Future<void> recall(String messageId) async { ... }
}
```

Bookmarks screen ("Tin nhắn quan trọng") có notifier RIÊNG `BookmarksListNotifier` vì data shape khác (pagination, mix from multiple DMs).

**Rationale**: Giữ pattern quen thuộc cho dev đã viết Pin/Reaction; tránh phân mảnh notifier.

**Alternatives considered**:
- Tách `BookmarkNotifier`, `HideNotifier` riêng: 4 notifier cho 1 screen, lock granularity quá nhỏ, không lợi → reject.

---

## R8. Idempotency của recall (FR-012)

**Decision**: Service check `if (msg.recalledAt != null) return existing_response;` trước khi cascade. Không phát event lần 2.

**Rationale**: Phía client retry (network hiccup) phải an toàn. Idempotency phải có cả ở DB level (`recalled_at` đã có) và service level (skip cascade nếu đã set).

---

## R9. Test pattern cho cascade

**Decision**: IT cho `RecallControllerIT`:
- Test 1: recall happy → assert `recalled_at` set, `text=null`, `recalledAt` != null.
- Test 2: recall idempotent → recall 2 lần, assert chỉ 1 event publish (verify `verify(centrifugo, times(1)).publish(...)`).
- Test 3: recall cascade reactions → seed 3 reactions, recall, assert `reactionRepo.findByMessageId(id)` empty.
- Test 4: recall cascade pin → seed pin, recall, assert `pinRepo.findByMessageId(id)` empty + 1 `pin_events` row mới với action='unpin'.
- Test 5: bookmark giữ → seed bookmark, recall, assert `bookmarkRepo.findByMessageId(id)` còn nguyên (test FR-013b).
- Test 6: 403 nếu caller != sender.
- Test 7: 404 nếu messageId không tồn tại.

Pattern này lặp lại cho `ForwardControllerIT`, `BookmarkControllerIT`, `HideControllerIT`.

---

## R10. Migration ordering

**Decision**: V5 → V9 độc lập với nhau, có thể chạy tuần tự:

- V5: ALTER `messages` ADD recalled_at, reply_to_*.
- V6: ALTER `messages` ADD forwarded_from_message_id, forward_batch_id.
- V7: CREATE TABLE `message_bookmarks`.
- V8: CREATE TABLE `user_message_hidden`.
- V9: CREATE TABLE `message_forward_batches`.

Lý do tách V5 + V6 (cùng ALTER messages): dễ rollback từng phần, dễ review diff.

**Rationale**: Flyway không hỗ trợ rollback chính thức, nhưng tách nhỏ giúp dev viết DOWN migration thủ công dễ hơn (nếu cần).

---

## Risks & Open questions

1. **Risk**: Forward batch lớn (200 inserts) có thể chậm trên DB dev → đo bench, nếu vượt 2s thì giảm limit hoặc thêm index/batch insert.
2. **Risk**: Recall cascade trong 1 transaction giữ row lock lâu → đo bench với conversation có pin + many reactions → nếu > 500ms thì tách publish ra ngoài transaction (sau commit).
3. **Open**: Báo cáo tin (Report) nằm trong "Tuỳ chọn khác" cũ nhưng đã bỏ — quyết định lại sau khi có moderation flow (phạm vi feature riêng).
4. **Open**: Khi user xoá tài khoản, bookmarks/hide entries phải cascade — sẽ định nghĩa ở migration V8/V7 (`ON DELETE CASCADE`).
