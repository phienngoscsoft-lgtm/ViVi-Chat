# Research — Feature 013 Conversation Info Panel

**Date**: 2026-05-19 | **Status**: Đã chốt — không còn unknown.

> Không có NEEDS CLARIFICATION nào trong spec. Phase 0 ở đây chỉ ghi nhận **decision + rationale + alternatives** cho các điểm thiết kế quan trọng.

---

## R1. Nơi lưu trạng thái Pin / Mute

**Decision**: Thêm 2 cột vào bảng `conversation_members`: `pinned_at TIMESTAMPTZ NULL` và `muted_until TIMESTAMPTZ NULL`.

**Rationale**:
- Pin & Mute là **per-user-per-conversation** (xem C1, FR-035). Mỗi user có view riêng.
- `conversation_members` đã là cầu nối N-N user ↔ conversation, có sẵn `user_id` và `conversation_id` — chỗ tự nhiên cho preference per-user.
- Dùng `TIMESTAMPTZ` thay vì BOOLEAN: vừa thể hiện trạng thái (NULL = off), vừa giữ được "khi nào pin" (sort theo `pinned_at` DESC) và "đến khi nào mute" (so sánh `muted_until > now()`).
- Vĩnh viễn = `muted_until` đặt năm 9999-12-31 (sentinel future). Không tạo bảng/cột flag riêng — tránh state thừa.

**Alternatives considered**:
- *(A)* Bảng riêng `conversation_preferences(user_id, conversation_id, ...)`: thêm bảng + join thừa. Bác.
- *(B)* JSONB column `preferences` trên `conversation_members`: index phức tạp, query khó. Bác.
- *(C)* BOOLEAN `is_pinned` + `is_muted` riêng: mất thông tin thời gian, không sort được. Bác.

---

## R2. Phát hiện URL trong tin nhắn

**Decision**: Extract URL **tại write-time** trong `DmService.sendDm`. Dùng regex `https?://[^\s)]+`. Lưu cờ `has_url BOOLEAN` + URL đầu tiên `first_url TEXT` lên bảng `messages`. Partial index `WHERE has_url = TRUE` để aggregator query nhanh.

**Rationale**:
- **Write-once / read-many**: tin gửi 1 lần nhưng có thể list link nhiều lần. Extract khi write rẻ hơn rất nhiều.
- Regex tối giản: chỉ bắt scheme `http(s)`. Không hỗ trợ `www.example.com` để tránh false positive cao (ai cũng viết tên website không scheme).
- `[^\s)]+` để cắt sạch URL trước whitespace hoặc dấu `)` (markdown-link style). Không phân tích markdown để tránh phức tạp.
- Partial index `WHERE has_url = TRUE` chỉ index ~10-20% tin (giả định) → tiết kiệm dung lượng + query rất nhanh.

**Alternatives considered**:
- *(A)* Trigger PostgreSQL trên `INSERT messages`: logic ở DB không testable bằng Java. Khó debug. Bác.
- *(B)* Bảng riêng `message_links(message_id, url, position)`: phức tạp, không cần — feature 013 chỉ hiện 1 URL đầu tiên. Bác.
- *(C)* Read-time scan với `text ~ 'https?://'`: full-table scan, chậm khi conversation lớn. Bác.
- *(D)* External library (Apache Commons Validator URL): regex đã đủ cho use case. Bác để giữ dep nhẹ.

---

## R3. Pagination cho Media / File / Link

**Decision**: Cursor-based pagination với key `created_at` (TIMESTAMPTZ). Parameter query `?before=<iso8601>&limit=<n>`.

**Rationale**:
- DESC scan với index `(conversation_id, created_at DESC)` cực nhanh.
- Cursor stable hơn offset (insert thêm tin không lệch trang).
- TIMESTAMPTZ có độ chính xác microsecond — đủ unique trong DM 1-1 (hai tin cùng microsecond rất hiếm). Nếu cần xử lý tie-break, kèm `id` (tiebreaker), nhưng thực tế chưa cần ở scale này.

**Alternatives considered**:
- *(A)* Offset-based (`?page=2&size=10`): lệch khi có insert mới. Bác.
- *(B)* Cursor `id`: phụ thuộc sequence, không tiện expose. Bác.
- *(C)* Keyset `(created_at, id)`: phức tạp hơn cần. Nếu thấy duplicate sẽ refactor sau.

---

## R4. Frontend Responsive Layout

**Decision**: `chat_shell.dart` dùng `LayoutBuilder` với breakpoint **1024 px** để chia 2 case:
- `width >= 1024`: 3 cột Row (`ConversationsList | ChatScreen | ConversationInfoPanel` — panel ẩn/hiện theo Riverpod state).
- `width < 1024`: giữ navigation hiện tại (1 cột); IconButton info push route `/chat/:id/info` fullscreen.

**Rationale**:
- 1024 px là điểm chuẩn iPad landscape, tablet 10", chrome desktop. Dưới ngưỡng → mobile-first.
- `LayoutBuilder` chạy mỗi lần resize → chuyển đổi mượt khi user kéo cửa sổ.
- Panel state quản lý qua Riverpod `infoPanelOpenProvider` (StateProvider bool), tránh prop drilling.

**Alternatives considered**:
- *(A)* `MediaQuery.of(context).size.width`: hoạt động nhưng `LayoutBuilder` chuẩn hơn (chỉ rebuild widget liên quan). Chấp nhận cả 2 trong code.
- *(B)* Persistent drawer Material: side drawer có animation push, nhưng UX Zalo là panel cố định bên phải — chọn Row chia cột.

---

## R5. State Management Panel

**Decision**: Riverpod providers thuần (không freezed thêm) — đủ cho scope:
- `infoPanelOpenProvider` — `StateProvider<bool>` (toggle panel mở/đóng).
- `conversationInfoProvider.family(conversationId)` — `FutureProvider.autoDispose.family<ConversationInfo, int>`.
- `conversationMediaProvider.family((conversationId, type))` — paginated.
- `conversationFilesProvider.family(conversationId)`, `conversationLinksProvider.family(conversationId)` — paginated.
- `sectionExpandedProvider.family((conversationId, sectionKey))` — `StateProvider<bool>` local, không persist.

**Rationale**:
- `autoDispose` để giải phóng cache khi panel đóng / route khác.
- `family` cho phép nhiều conversation tồn tại song song.
- Pin/Mute không tạo provider riêng — gọi method trên repository rồi `ref.invalidate(conversationsProvider)` để re-sort.

**Alternatives considered**:
- *(A)* Riverpod Notifier + freezed state class: thừa cho scope (mỗi section đơn giản). Bác để giữ code dễ xoá (G5).
- *(B)* `ChangeNotifier`: dự án dùng Riverpod, nhất quán. Bác.

---

## R6. UX bottom sheet Mute

**Decision**: Vẽ `ModalBottomSheet` với 4-5 ListTile (4 lựa chọn cố định + 1 "Bỏ tắt thông báo" chỉ khi đang mute). Đóng sheet sau khi user chọn → gọi API, hiển thị SnackBar xác nhận.

**Rationale**:
- Sheet là pattern Flutter chuẩn cho lựa chọn ít option.
- Hiển thị conditional "Bỏ tắt thông báo" khớp C12 — gọn, không cần dialog xác nhận thừa.
- Optimistic update: đổi state local trước, rollback nếu API lỗi.

**Alternatives considered**:
- *(A)* Dropdown trong panel: chiếm space, không quen UX mobile. Bác.
- *(B)* Dialog: cản trở luồng, nặng nề. Bác.

---

## R7. Endpoint membership check

**Decision**: Tất cả endpoint mới đi qua filter JWT có sẵn để extract `userId`, sau đó **service tự verify** membership bằng `ConversationMemberRepository.existsByConversationIdAndUserId(...)`. Nếu không là member → ném `AccessDeniedException` mapped sang HTTP 403 qua `@RestControllerAdvice`.

**Rationale**:
- Spring Security đã không full-enable (chỉ BCrypt) — không có `@PreAuthorize` ready. Verify thủ công đơn giản, rõ ràng, dễ test.
- Reuse pattern hiện có ở `DmService` / `MessagePin`.

**Alternatives considered**:
- *(A)* Bật full Spring Security + `@PreAuthorize`: thêm dep nặng, ảnh hưởng các endpoint hiện có. Bác.
- *(B)* Aspect/interceptor riêng `@MembershipRequired`: chỉ cần 6 endpoint, thêm meta-programming không xứng. Bác.

---

## R8. Test strategy

**Decision**:
- **Unit**: `UrlExtractorTest` test 10-15 case (no URL, 1 URL, multiple URL, URL trong markdown link, URL với query+anchor, URL trong code block, edge cases).
- **Integration** (Testcontainers Postgres): mỗi controller mới có IT với `@Nested` theo từng nhóm action (happy / 403 / 404). Reuse pattern `AuthControllerIT.java`.
- **Frontend**: 3 widget test (`InfoSection` collapse/expand, `MediaGrid` 8 thumb + empty, `MuteDurationSheet` 4 option + conditional unmute).

**Rationale**: Áp dụng quy ước test backend trong CLAUDE.md (DisplayName tiếng Việt, `@Nested` theo nhóm hành vi, AAA structure, FR trace comment).

**Alternatives considered**: E2E test (Playwright Flutter Web) — quá nặng ở scope feature; để stage manual smoke test trong quickstart.md.
