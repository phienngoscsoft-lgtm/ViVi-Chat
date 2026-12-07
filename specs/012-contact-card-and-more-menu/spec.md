# Feature Specification: Contact Card & More Menu

**Feature Branch**: `012-contact-card-and-more-menu`

**Created**: 2026-05-19

**Status**: Draft

**Input**: User description: "012-contact-card-and-more-menu — Gửi \"danh thiếp\" (contact card) chia sẻ user trong danh bạ: reuse UserSearchScreen → snapshot info (userId/username/displayName/avatar) → message contentType=\"contact\" với field contact. Bubble contact card có avatar + tên + nút \"Mở chat\" → điều hướng tới DM với user đó. Thêm menu \"...\" trong composer (more_actions_sheet.dart) gom các stub voice/location/vote (chỉ placeholder, NOT implement). Backend reuse pattern single endpoint POST /messages với field optional contact (đã chốt từ clarify 011). MessageContentType.CONTACT. Out of scope: voice/location/vote thực sự, gửi contact tới ngoài app (export vCard). Privacy: chỉ snapshot publicly-visible info (id/username/displayName/avatar), KHÔNG share email/phone."

## Clarifications

### Session 2026-05-19

- Q: UX flow khi tap "Gửi danh thiếp" — search route push vs modal vs embed dialog? → A: Option B — Mở **modal route mới `/pick-contact`** (fullscreen), reuse phần search UI của UserSearchScreen qua widget tách ra; tap user → pop route + deliver contact tới DM. Tránh overload `/search` route global.
- Q: Search có cho phép tự chọn chính mình không? → A: Option B — **Loại trừ self** (giữ behavior backend `/api/users/search` mặc định). Self không xuất hiện trong kết quả search ở pick-contact mode. Bỏ edge case "tự quảng bá danh thiếp".

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Gửi danh thiếp user trong app (Priority: P1)

User A đang chat với B và muốn giới thiệu C cho B. A mở menu "..." trong composer → chọn "Gửi danh thiếp" → màn search hiện ra → A tìm và chọn C → 1 tin nhắn dạng card xuất hiện trong DM, hiển thị avatar + tên C + nút "Mở chat". B tap nút "Mở chat" → app điều hướng tới DM với C (auto-create nếu chưa có).

**Why this priority**: Đây là toàn bộ giá trị của feature — kết nối user qua user trong cùng app. Bao phủ end-to-end: composer → search → send → render bubble → tap → navigate.

**Independent Test**: A và B trong DM. A có C trong cùng app (đã từng chat hoặc tìm thấy qua search). A tap "...", chọn "Gửi danh thiếp" → màn search → gõ tên C → tap → card xuất hiện ở A. Trong vòng 1.5s, B nhận realtime thấy card C. B tap "Mở chat" → app mở DM giữa B và C.

**Acceptance Scenarios**:

1. **Given** composer đang focus và DM mở, **When** user tap nút "..." trong action rail, **Then** bottom sheet "Tuỳ chọn khác" mở với danh sách action.
2. **Given** bottom sheet đang mở, **When** user tap "Gửi danh thiếp", **Then** bottom sheet đóng + màn search user mở.
3. **Given** màn search user mở, **When** user tap 1 kết quả search, **Then** snapshot info user đó (id/username/displayName/avatar) → gửi tin contentType=contact + đóng search màn về DM.
4. **Given** A vừa gửi card C, **When** trang B đang mở DM với A, **Then** card C xuất hiện ở B realtime trong 1.5s, hiển thị avatar + displayName + username + nút "Mở chat".
5. **Given** B đang xem card C, **When** B tap nút "Mở chat", **Then** app điều hướng tới `/chat/<C-id>` (auto-create DM nếu chưa tồn tại).
6. **Given** A reload trang, **When** A mở lại DM với B, **Then** lịch sử tin nhắn hiển thị card C đúng vị trí + thứ tự thời gian.

---

### User Story 2 — Menu "..." gom các stub voice/location/vote (Priority: P2)

User mở composer thấy nút "..." cuối hàng action. Tap nút mở bottom sheet liệt kê các tính năng "sắp ra mắt": **Tin nhắn thoại**, **Vị trí**, **Bình chọn**, cùng với action chính **Gửi danh thiếp** đã thực hiện. Tap stub → snackbar thông báo "Tính năng đang phát triển" (giống pattern hiện có ở 005-009).

**Why this priority**: Đẩy các stub khỏi action rail chính (đỡ rối UI), gom vào 1 chỗ "more actions" theo style Zalo/Messenger. Không cần implement tính năng thật.

**Independent Test**: Mở composer → tap "..." → bottom sheet hiện 4 item (1 hoạt động + 3 stub). Tap "Tin nhắn thoại" → snackbar "Tính năng đang phát triển", sheet vẫn mở. Tap "Gửi danh thiếp" → sheet đóng, search user mở.

**Acceptance Scenarios**:

1. **Given** composer rỗng, **When** user tap "...", **Then** bottom sheet "Tuỳ chọn khác" mở liệt kê 4 item: Gửi danh thiếp / Tin nhắn thoại / Vị trí / Bình chọn.
2. **Given** sheet đang mở, **When** user tap 1 item stub (vd "Vị trí"), **Then** snackbar "Tính năng đang phát triển" hiển thị, sheet KHÔNG đóng (user còn lựa chọn khác).
3. **Given** sheet đang mở, **When** user tap "Gửi danh thiếp", **Then** sheet đóng và search user mở.
4. **Given** sheet đang mở, **When** user tap ngoài sheet hoặc nhấn ESC/back, **Then** sheet đóng, focus quay về composer.

---

### Edge Cases

- **Gửi danh thiếp chính mình KHÔNG khả dụng**: backend `/api/users/search` mặc định exclude caller (đã có từ feature 001) → self không xuất hiện trong search result của pick-contact mode. User không có thao tác này.
- **Gửi danh thiếp user đã bị xoá** (user C bị xoá khỏi DB sau khi A đã gửi card): bubble vẫn hiển thị snapshot info A đã gửi (id/username/displayName/avatar tại thời điểm gửi); nút "Mở chat" tap → mở `/chat/<deletedUserId>` → màn chat hiển thị state "User không tồn tại" hoặc 404 từ history endpoint (tuỳ FE hiện tại xử lý).
- **Snapshot info bị stale** (C đổi displayName sau khi A gửi card): card vẫn hiển thị displayName cũ (snapshot tại thời điểm gửi). UI không refresh — đồng nhất với pattern reply quote snippet của feature 003.
- **Gửi card khi đang ở chế độ multi-select**: nút "..." disable cùng với composer (FR cross-cutting).
- **Card bị recall**: bubble đổi thành "Tin nhắn đã thu hồi" giống mọi loại tin khác (FR 003).
- **Card bị reply / forward / react / bookmark / hide-for-me**: hoạt động đúng cơ chế message-id từ 003 — y hệt sticker (FR-019 của 011).
- **Avatar URL trống**: bubble dùng avatar fallback theo seed (logic AvatarWithPresence đã có).
- **Click nút "Mở chat" trên card chính mình**: không điều hướng (current DM) hoặc snackbar nhẹ "Đây là chính bạn".

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Composer DM MUST có nút "..." trong hàng action rail; tap mở bottom sheet "Tuỳ chọn khác".
- **FR-002**: Bottom sheet "Tuỳ chọn khác" MUST hiển thị danh sách 4 action: "Gửi danh thiếp" (active), "Tin nhắn thoại" (stub), "Vị trí" (stub), "Bình chọn" (stub).
- **FR-003**: Tap "Gửi danh thiếp" MUST đóng sheet và push **modal route mới `/pick-contact`** (fullscreen) reuse phần search UI của `UserSearchScreen` qua widget chung. Khi user tap 1 kết quả → pop route + callback deliver `UserSummary` về DM để gửi tin contact.
- **FR-004**: Tap 1 stub action (Tin nhắn thoại / Vị trí / Bình chọn) MUST hiển thị snackbar "Tính năng đang phát triển" và GIỮ sheet mở để user có lựa chọn khác.
- **FR-005**: Khi user chọn 1 kết quả search → backend MUST nhận request với field `contact` chứa snapshot info `{userId, username, displayName, avatarUrl?}` và lưu message với content type "contact".
- **FR-006**: Snapshot info MUST chỉ chứa thuộc tính publicly-visible: id, username, displayName, avatar URL (nếu có). KHÔNG bao gồm email, phone, hoặc bất kỳ PII nào khác.
- **FR-007**: Bubble contact card MUST render: avatar (lớn, dùng cùng widget với conversation list), displayName (đậm), username (`@username` nhạt), nút "Mở chat" (FilledButton).
- **FR-008**: Tap nút "Mở chat" MUST điều hướng tới route `/chat/<userId>` (auto-create DM nếu chưa có — logic đã có ở user search hiện tại).
- **FR-009**: Bubble contact card khi recalled MUST hiển thị placeholder "Tin nhắn đã thu hồi" giống mọi loại tin khác; thông tin contact không lộ.
- **FR-010**: Lịch sử DM MUST trả tin contact với đầy đủ snapshot info để client render mà không cần round-trip thêm. Server tin client gửi snapshot — KHÔNG re-fetch từ DB tại thời điểm serialize (snapshot tại send-time, đồng nhất với reply ref pattern của 003).
- **FR-011**: Backend MUST mở rộng endpoint hiện tại `POST /api/chat/dm/{peerId}/messages` để chấp nhận thêm field optional `contact` (mutually exclusive với `text` / `attachment` / `stickerId` — đúng 1 nhóm non-null). Vi phạm → 400 `CONFLICTING_FIELDS`.
- **FR-012**: Backend MUST validate `contact.userId` tồn tại trong bảng users tại thời điểm send → nếu không → 400 `INVALID_CONTACT`. Các field còn lại (username/displayName/avatarUrl) tin client snapshot.
- **FR-013**: Tin nhắn contact MUST hỗ trợ cross-cutting (reply / forward / react / bookmark / recall / hide-for-me) y hệt mọi loại tin khác (reuse cơ chế message-id của 003).
- **FR-014**: Khi 1 user gửi card, peer trong DM MUST nhận realtime trong thời gian tương đương tin text (cùng kênh `chat:dm:*`).
- **FR-015**: Defense-in-depth: nếu vì lý do nào đó (vd: bug cache, race condition khi đổi user, hoặc card được forward giữa các user) một card hiển thị `contact.userId` trùng caller hiện tại, tap "Mở chat" MUST không điều hướng + hiển thị snackbar "Đây là chính bạn". Trường hợp thường: không xảy ra vì search đã exclude self.
- **FR-016**: Khi forward 1 tin contact, server MUST copy snapshot info sang tin mới (giống cách 011 forward sticker_id) — không re-fetch.
- **FR-017**: Forward danh thiếp đa-recipient (≤10) MUST hoạt động qua endpoint forward hiện hữu (003); content_type của tin mới = "contact" để recipient render đúng widget.

### Key Entities *(include if feature involves data)*

- **Contact Snapshot**: Một bản chụp publicly-visible info của 1 user tại thời điểm gửi. Thuộc tính: userId, username, displayName, avatarUrl (optional). KHÔNG chứa email/phone/PII. Lưu thẳng vào message dưới dạng 4 cột mới (denormalized — không tham chiếu user table sau khi gửi).
- **Message (mở rộng)**: Thêm 4 cột nullable: `contact_user_id`, `contact_username`, `contact_display_name`, `contact_avatar_url`. Khi `content_type = 'contact'` → các cột này NOT NULL business-rule. Mutually exclusive với attachment_*/sticker_id.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 95% lượt gửi card hiển thị ở phía peer trong dưới 1.5 giây kể từ lúc sender tap chọn (p95 LAN).
- **SC-002**: Tap "..." → bottom sheet hiển thị danh sách action trong dưới 100ms.
- **SC-003**: Tap "Gửi danh thiếp" → màn search user mở trong dưới 300ms.
- **SC-004**: 100% card render đầy đủ avatar/displayName/username/button "Mở chat" theo design (không lệch layout, không lỗi parse).
- **SC-005**: 0 PII (email/phone) bị lộ qua API hoặc payload realtime — kiểm tra qua review code + audit response shape.
- **SC-006**: Tap "Mở chat" trên card → app điều hướng tới đúng `/chat/<userId>` trong dưới 300ms; auto-create DM nếu chưa có.
- **SC-007**: Toàn bộ cross-cutting (reply / forward / react / bookmark / recall / hide-for-me) chạy đúng trên tin contact, ngang ngửa kết quả với tin ảnh/sticker (không regression).

## Assumptions

- **Reuse `UserSearchScreen` cho luồng search**: Đã có sẵn từ feature 001 — màn này tìm user prefix(username) + substring(displayName), loại trừ caller. Khi tap user → callback nhận `UserSummary`, snapshot info → gửi contact. KHÔNG phải mở `/search` route global; có thể wrap `UserSearchScreen` trong dialog/fullscreen modal cho UX flow.
- **Snapshot tại send-time, không live re-fetch**: Đồng nhất với 003 reply quote pattern. Nếu user C đổi tên sau khi gửi card → tin cũ vẫn hiển thị tên cũ. Trade-off accepted vì tránh privacy leak (nếu user đổi displayName để ẩn, không nên re-fetch lộ tên mới).
- **Avatar URL pattern**: Hiện tại app chưa có upload avatar; `avatarUrl` có thể null hoặc render qua seed pattern (AvatarWithPresence). Khi feature upload avatar sau (Phase 5?) sẽ tự fill.
- **Backend KHÔNG validate snapshot username/displayName trùng DB**: chỉ validate `userId` tồn tại (FR-012). Lý do: snapshot có thể outdated nhưng vẫn hợp lệ.
- **Single endpoint shape**: Reuse `POST /messages` với field optional `contact` — đã chốt từ clarify 011 (option A). Không tách endpoint riêng cho contact.
- **Stub actions (voice/location/vote)**: KHÔNG implement — chỉ hiển thị placeholder + snackbar. Mỗi cái sẽ là feature riêng sau (013/014/015).
- **No backend stub endpoint**: voice/location/vote không cần endpoint backend trong v1; FE-only stub action.
- **Reaction/Reply/Forward/Bookmark/Recall/Hide trên contact**: Đã được hỗ trợ kiến trúc từ feature 003 ở mức message-id; không cần thay đổi business logic.

## Out of Scope

- Implement thực sự tính năng tin nhắn thoại (sẽ là feature 013+ nếu cần).
- Implement chia sẻ vị trí (Google Maps integration).
- Implement bình chọn / poll trong tin nhắn.
- Export contact ra vCard / chia sẻ ngoài app.
- Chia sẻ contact qua link/QR code (deep link).
- Suggest contact theo lịch sử chat (auto-suggest).
- Card chứa thông tin extended (email/phone/social links) — chỉ public username/displayName/avatar.
- Multi-select user để gửi cùng lúc nhiều card trong 1 message (mỗi card vẫn là 1 message riêng nếu cần).
- Group invite via contact card (chưa có group chat — Phase 3).
