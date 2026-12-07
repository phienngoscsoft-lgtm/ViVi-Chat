# Phase 0 — Research: Contact Card & More Menu

**Feature**: 012-contact-card-and-more-menu | **Date**: 2026-05-19

Mọi unknown trong Technical Context của [plan.md](plan.md) được xử lý dưới đây.

---

## R1. Snapshot vs live re-fetch — strategy lưu contact info

**Decision**: **Denormalized snapshot** — 4 cột nullable `contact_user_id`, `contact_username`, `contact_display_name`, `contact_avatar_url` trên bảng `messages`. KHÔNG live JOIN với users table khi serialize.

**Rationale**:
- **Privacy**: Nếu user C đổi displayName từ "Charlie Pub" → "Charlie Pri" để ẩn, các card cũ vẫn hiển thị tên cũ → C bị lộ identity hiện tại. Snapshot tránh điều này.
- **Performance**: Không cần JOIN; query history trả thẳng.
- **Đồng nhất với reply quote 003**: Cũng snapshot snippet + senderName tại send-time.
- **Đồng nhất với attachment 008**: Pattern 4+ cột denormalized.

**Alternatives considered**:
- Live JOIN với users table: gây privacy leak khi user đổi tên + N+1 risk.
- Bảng riêng `message_contacts(message_id PK, user_id, username, displayName, avatarUrl)`: phình schema không cần thiết — 4 cột là đủ và tương đồng pattern `attachment_*`.
- Lưu chỉ `contact_user_id` + lookup tên lúc render: trade-off privacy + perf bất lợi.

---

## R2. Validate `contact.userId` tại send-time — strict vs lenient?

**Decision**: **Strict** — DmService gọi `UserRepository.findById(contact.userId)`; nếu không tồn tại → 400 `INVALID_CONTACT`. Các field còn lại (username/displayName/avatarUrl) tin client snapshot.

**Rationale**:
- Defense-in-depth: client có thể đẩy `userId` không tồn tại (vd bug FE hoặc malicious script).
- KHÔNG verify username/displayName trùng DB hiện tại vì snapshot có thể outdated nhưng vẫn hợp lệ.
- Race condition (user C tự xoá account ngay sau khi A search): cực hiếm, chấp nhận; nếu happen, A nhận 400 và snackbar lỗi.

**Alternatives considered**:
- Lenient (chấp nhận mọi userId): mở cửa cho fake card / spam.
- Strict cả 4 field (username/displayName phải match): không khả thi vì user có thể đổi name giữa search và send (< 1s race window).

---

## R3. Pick-contact route — modal fullscreen vs dialog

**Decision**: Route `/pick-contact` push qua `go_router`, fullscreen route (replicate UX của `/search` hiện hữu). Reuse phần search UI của `UserSearchScreen` bằng cách tách phần search logic + result list thành widget chung `UserSearchPane` (1 lần refactor nhỏ), sau đó vừa `UserSearchScreen` (mở chat) và `PickContactScreen` (deliver contact) đều consume widget này với callback khác nhau.

**Rationale**:
- Modal fullscreen route tự nhiên hơn dialog cho luồng search-heavy.
- Tách `UserSearchPane` là cross-cutting refactor 1 lần — feature 010 sau nếu cần cũng dùng được.
- Pop route + return value qua `Navigator.pop(context, contactRef)` là pattern Flutter chuẩn.

**Alternatives considered**:
- showDialog inline trên DM route: dialog full-height trên web/mobile UX kém; harder để cuộn list dài.
- Tạo widget riêng hoàn toàn (copy code UserSearchScreen): duplicate code, không tốt cho maintain.
- Push `/search` route hiện hữu + query param `mode=pick-contact`: overload semantic, code path phức tạp.

**Implementation note**: Refactor `UserSearchScreen` → `lib/features/user_search/user_search_pane.dart` (Consumer widget có callback `onTapUser`). Sau đó `UserSearchScreen` wrap `UserSearchPane` với callback mặc định (mở chat); `PickContactScreen` wrap với callback `Navigator.pop(context, user)`.

---

## R4. Forward contact snapshot — copy vs lookup tại forward-time

**Decision**: **Copy snapshot** từ tin gốc sang tin mới khi forward (giống cách 011 forward sticker_id). KHÔNG re-fetch user info tại thời điểm forward.

**Rationale**:
- Đồng nhất với privacy decision của R1.
- Nếu user C đổi tên giữa lúc A gửi card → B forward → recipient thấy displayName cùng version với tin gốc.
- Đơn giản code: ForwardService chỉ cần copy 4 cột `contact_*` thêm vào `MessageEntity` mới (cùng pattern với 011 sticker_id và 008 attachment).

**Alternatives considered**:
- Re-fetch tại forward: privacy leak (đổi tên bị lộ tới recipient nhánh forward).
- Forward chỉ contact_user_id, lookup lúc render: gây N+1 + privacy issue.

---

## R5. Bubble card style — Material default vs custom Zalo-style

**Decision**: Card layout (style Zalo PC):
- **Row**: avatar 56×56 trái → 2 dòng text giữa (displayName đậm 14sp + `@username` 12sp xám) → button "Mở chat" phải (text button hoặc icon button).
- **Border**: rounded 8, background đồng nhất với bubble (mình: light-blue 0xFFDBEBFF, peer: paneBg trắng), không shadow thêm.
- **Min width**: 220, **max width**: 280.
- KHÔNG có khung đặc biệt — chỉ là card nằm trong bubble như file (009).

**Rationale**:
- Inset trong bubble (giống 009 file) tận dụng padding bubble sẵn có (12,8,12,6) → không double padding.
- Avatar lớn vừa đủ để recognize user, không tốn nhiều không gian.
- "Mở chat" button text rõ ý hơn icon-only.

**Alternatives considered**:
- noBubble (giống ảnh/sticker): mất visual cue "đây là card đặc biệt"; card không phải media full-bleed.
- Avatar to 80×80: tốn không gian, phá density của list.
- Icon-only button: ambiguous với reply/forward action.

---

## R6. Migration shape — gộp 4 ADD COLUMN trong 1 file

**Decision**: 1 file `V13__messages_contact_ref.sql` chứa 4 `ALTER TABLE messages ADD COLUMN contact_*`. KHÔNG cần index riêng (query không filter theo contact_user_id; chỉ JOIN khi serialize).

**Rationale**:
- 4 cột cùng feature → 1 migration cho dễ rollback.
- VARCHAR thay vì FK cứng tới `users.id` → cho phép user bị xoá nhưng tin cũ vẫn render (giống cách 011 soft FK sticker_id).
- Không có index — câu query history không filter theo contact_*; câu validate dùng `UserRepository.findById` (index sẵn trên users.id).

---

## R7. Bottom sheet "Tuỳ chọn khác" — design

**Decision**: `MoreActionsSheet` widget riêng (`message_composer/more_actions_sheet.dart`). ListView 4 item:
1. **Gửi danh thiếp** (icon `Icons.contact_phone_outlined`, active, tap → callback)
2. **Tin nhắn thoại** (icon `Icons.mic_none`, stub → snackbar)
3. **Vị trí** (icon `Icons.location_on_outlined`, stub → snackbar)
4. **Bình chọn** (icon `Icons.poll_outlined`, stub → snackbar)

Style: bottom sheet với rounded top, height ~360 (40% screen), header "Tuỳ chọn khác" + danh sách. Tap stub → snackbar "Tính năng đang phát triển" — sheet giữ mở (FR-004).

**Rationale**:
- 4 item vừa với 1 màn sheet không scroll.
- Stub action giữ sheet mở giúp user dễ tìm action khác mà không phải reopen.
- Icon prefix nhất quán với action rail trong composer.

**Alternatives considered**:
- PopupMenuButton: nhỏ, không phù hợp mobile.
- Dialog modal: quá nặng cho 4 action.

---

## R8. Test strategy

**Decision**:
- Backend IT `DmServiceContactIT` (Testcontainers Postgres): cover send happy + `INVALID_CONTACT` + `CONFLICTING_FIELDS` (text + contact + sticker xảy ra ≥2) + history return contact + forward preserve snapshot.
- Frontend widget test `MessageBubbleContact`: render đầy đủ avatar/name/username + tap "Mở chat" → callback fire với đúng userId; render khi `isMine` (chính card userId trùng caller) → defense-in-depth snackbar.
- Frontend widget test `MoreActionsSheet`: render 4 item; tap "Gửi danh thiếp" → onPickContact callback; tap stub → snackbar; sheet giữ mở khi stub.
- Frontend widget test `PickContactScreen`: list user mock; tap user → pop với contactRef đúng.
- Frontend unit/widget cho `ContactRef.fromJson/toJson` parse roundtrip.

**Rationale**: theo CLAUDE.md DoD — endpoint mới ≥1 IT, widget mới ≥1 widget test, model mới ≥1 unit test.

**Alternatives considered**:
- Skip widget test cho MoreActionsSheet: vi phạm DoD.
- E2E browser test: chưa có infra, out of scope.

---

## R9. Centrifugo payload — contact field shape

**Decision**: `MessagePayload.contact` field optional `ContactRef` chứa `{userId, username, displayName, avatarUrl}`. Recall/hide → null như các field nhạy cảm khác.

**Rationale**: đồng nhất với pattern attachment/sticker — null khi recalled.

---

## R10. Refactor UserSearchScreen → UserSearchPane

**Decision**: Refactor 1 lần tách phần search logic + result list của `UserSearchScreen` thành widget chung `UserSearchPane(onTapUser: ValueChanged<UserSummary>)`. `UserSearchScreen` giữ AppBar + wrap pane với callback `context.push('/chat/${user.id}')`. `PickContactScreen` AppBar "Chọn danh thiếp" + wrap pane với callback `Navigator.of(context).pop(user)`.

**Rationale**:
- "Three similar lines is better than premature abstraction" — đây là lần thứ 2 cần search UI (1: search global, 2: pick-contact); justified refactor.
- Đỡ duplicate code.

**Alternatives considered**:
- Copy paste full code: 2 file sửa song song mỗi khi đổi search logic. Bad maintainability.
- Tách quá sớm trước khi rõ pattern: chưa cần, đợi đến đúng case này.
