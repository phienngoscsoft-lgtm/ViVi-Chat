# Feature Specification: Panel "Thông tin hội thoại" (Conversation Info Panel)

**Feature Branch**: `013-conversation-info-panel`

**Created**: 2026-05-19

**Status**: Draft

**Input**: User description: Panel hiển thị thông tin của một hội thoại DM 1-1, lấy cảm hứng từ Zalo. Gồm: hồ sơ người chat, hàng action nhanh (tắt thông báo / ghim hội thoại / tạo nhóm), kho ảnh-video, kho file, kho link. KHÔNG bao gồm thiết lập bảo mật, đổi tên gợi nhớ, nhắc hẹn, tạo nhóm thực sự.

---

## Clarifications

Các quyết định đã được chốt mà không cần dừng hỏi người dùng (tự suy luận từ context Zalo + repo hiện tại):

| # | Câu hỏi | Quyết định | Lý do |
|---|---------|-----------|-------|
| C1 | Pin/Mute là per-user hay per-conversation? | **Per-user-per-conversation** (lưu trên `conversation_members`). | Mỗi người có thể ghim/tắt thông báo riêng — đối phương không bị ảnh hưởng. Phù hợp UX Zalo. |
| C2 | Khi mute, người dùng có thấy tin nhắn mới trong list không? | **Có**, nhưng badge unread bị "làm mờ" (grey-out) và không hiện push-notification. | Hành vi quen thuộc Zalo / Messenger. |
| C3 | Sort danh sách conversation khi có ghim? | **Pinned trên cùng (sort theo `pinned_at` DESC), phần còn lại sort `last_message_at` DESC.** | Phù hợp UX phổ biến. |
| C4 | "Tạo nhóm" ở feature 013 hành xử ra sao? | **Render nút disabled** + tooltip/toast "Sắp ra mắt" khi tap. | Feature 014 sẽ implement thật; tránh dead-end ở UI. |
| C5 | Section "Danh sách nhắc hẹn" có ở 013 không? | **Không**. Để feature 015. | Tách scope. |
| C6 | "Đổi tên gợi nhớ" (icon bút chì cạnh tên) ở 013 ra sao? | **Render icon ở header nhưng disabled** + tooltip "Sắp ra mắt". Feature 016 sẽ active. | Giữ layout cuối cùng để 016 chỉ cần nhúng logic. |
| C7 | Trạng thái online của peer lấy từ đâu? | **Best-effort** từ presence Centrifugo nếu hệ thống đã có; nếu không sẵn → ẩn dòng status, không block panel. | Không thêm phụ thuộc mới. |
| C8 | Section "Ảnh/Video", "File", "Link" — định nghĩa "gần nhất" là gì? | **Sắp xếp theo `created_at` DESC** (thời điểm gửi tin). Soft-deleted message bị loại. | Đơn giản, nhất quán. |
| C9 | Link aggregator nhận dạng URL bằng cách nào? | **Regex chuẩn `https?://...`** áp dụng tại thời điểm gửi tin (write-time). Lưu cờ `has_url` + URL đầu tiên `first_url` trên message. | Tránh full-table scan; aggregator query nhẹ. |
| C10 | Tin nhắn có URL nhưng kèm attachment (vd image kèm caption có link) thì hiển thị ở section nào? | **Cả hai**: vẫn là image trong Media, đồng thời là link trong Link. | Hành vi Zalo: link section bao trùm mọi tin có URL. |
| C11 | Ngưỡng breakpoint chuyển giữa side-by-side panel và fullscreen route? | **1024 px**. | Phù hợp tablet landscape + desktop. |
| C12 | "Bỏ tắt thông báo" hiện ở đâu? | Cùng bottom sheet mute, **là option cuối** chỉ hiện khi đang mute. | UX gọn. |

---

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Mở panel & quản lý nhanh hội thoại (Priority: P1)

Người dùng đang chat với bạn bè. Họ muốn xem thông tin nhanh của đối phương (avatar, tên), tắt thông báo khi đang họp, hoặc ghim hội thoại quan trọng lên đầu danh sách.

**Why this priority**: Đây là backbone của panel — nếu chỉ có US1 đã có MVP có giá trị (xem hồ sơ + pin/mute). Các kho media/file/link là bổ sung.

**Independent Test**: Mở panel từ ChatScreen → thấy avatar + tên + 3 nút action. Bấm ghim → conversation lên đầu danh sách. Bấm tắt thông báo → chọn 1 giờ → icon mute hiện trên item conversation, badge unread grey-out.

**Acceptance Scenarios**:

1. **Given** đang xem một DM 1-1, **When** người dùng bấm icon "i" trên AppBar, **Then** panel "Thông tin hội thoại" mở ra (side-by-side trên màn ≥1024px, fullscreen route trên màn nhỏ hơn).
2. **Given** panel đang mở, **When** người dùng nhìn header, **Then** thấy avatar lớn (tròn), tên hiển thị (display name), @username, trạng thái online (nếu có), icon bút chì disabled cạnh tên.
3. **Given** panel đang mở, **When** người dùng tap "Ghim hội thoại", **Then** conversation được pin (icon chuyển trạng thái active), và khi quay về danh sách conversations sẽ thấy nó ở trên cùng với icon pin nhỏ.
4. **Given** một conversation đang được pin, **When** người dùng tap "Ghim hội thoại" lần nữa, **Then** pin bị huỷ, conversation trở về vị trí sort theo `last_message_at`.
5. **Given** panel đang mở, **When** người dùng tap "Tắt thông báo", **Then** bottom sheet hiện với 4 lựa chọn: 1 giờ / 4 giờ / 8 giờ / Đến khi mở lại.
6. **Given** đã chọn "1 giờ", **When** quay về danh sách conversations, **Then** thấy icon mute (chuông gạch) trên item conversation, badge unread bị mờ đi.
7. **Given** đang mute, **When** mở lại bottom sheet mute, **Then** thấy thêm option "Bỏ tắt thông báo" ở cuối. Chọn nó → mute bị xoá ngay.
8. **Given** panel đang mở, **When** người dùng tap "Tạo nhóm trò chuyện", **Then** hệ thống hiển thị thông báo "Sắp ra mắt" (nút disabled hoặc toast) — không có hành động nào khác.
9. **Given** panel đang mở trên màn rộng, **When** người dùng tap lại icon "i" trên AppBar, **Then** panel đóng và ChatScreen mở rộng lấp khoảng trống.

---

### User Story 2 — Xem lại ảnh / video đã chia sẻ (Priority: P2)

Người dùng muốn tìm lại nhanh ảnh đối phương từng gửi cách đây vài ngày, không phải scroll ngược lên dài.

**Why this priority**: Đây là feature media-heavy nhất trong panel, dùng rất nhiều. Có thể ship sau US1 mà US1 vẫn dùng được.

**Independent Test**: Gửi vài ảnh/video qua chat, mở panel → thấy lưới 8 thumbnail mới nhất với icon play overlay cho video. Bấm "Xem tất cả" → screen browse paginated.

**Acceptance Scenarios**:

1. **Given** trong hội thoại đã có nhiều ảnh và video, **When** mở panel, **Then** section "Ảnh/Video" hiển thị lưới 4×2 = 8 thumbnail mới nhất (mix ảnh + video, sắp xếp DESC theo thời gian gửi).
2. **Given** một thumbnail là video, **When** render, **Then** có icon play overlay ở góc dưới-phải để phân biệt với ảnh tĩnh.
3. **Given** chưa có ảnh/video nào trong hội thoại, **When** mở panel, **Then** section hiển thị empty state văn xuôi "Chưa có Ảnh/Video được chia sẻ trong hội thoại này" (không có lưới rỗng).
4. **Given** có nhiều hơn 8 ảnh/video, **When** bấm "Xem tất cả", **Then** mở screen fullscreen với lưới đầy đủ + paginated (cuộn để load thêm theo cursor).
5. **Given** ở screen "Xem tất cả", **When** tap một thumbnail, **Then** mở viewer của tin nhắn gốc (đã có sẵn trong app).
6. **Given** section đang mở, **When** người dùng tap header section, **Then** section collapse/expand (smooth animation).

---

### User Story 3 — Xem lại file đã chia sẻ (Priority: P3)

Người dùng muốn tìm lại file PDF / tài liệu đối phương đã gửi tuần trước.

**Why this priority**: Tần suất thấp hơn ảnh, nhưng cần thiết khi cần.

**Independent Test**: Gửi vài file, mở panel → thấy 5 file gần nhất với icon mime, tên, dung lượng, ngày. Tap "Xem tất cả" → screen list đầy đủ.

**Acceptance Scenarios**:

1. **Given** trong hội thoại có file đã gửi, **When** mở panel, **Then** section "File" hiển thị 5 file gần nhất.
2. **Given** mỗi item file, **When** render, **Then** hiển thị: icon theo loại (pdf/doc/xls/zip/generic), tên file, kích thước human-readable (vd "2.3 MB"), ngày gửi (dd/MM).
3. **Given** chưa có file nào, **When** render section, **Then** empty state "Chưa có File được chia sẻ trong hội thoại này".
4. **Given** có nhiều hơn 5 file, **When** tap "Xem tất cả", **Then** mở screen paginated.
5. **Given** ở list file, **When** tap một item, **Then** kích hoạt hành vi mở/tải file (handler từ message bubble file hiện có).

---

### User Story 4 — Xem lại link đã chia sẻ (Priority: P3)

Người dùng muốn tìm lại URL bạn từng share để click lại.

**Why this priority**: Tần suất tương tự file. Có thể ship cùng US3.

**Independent Test**: Gửi vài tin nhắn có URL, mở panel → thấy 5 link gần nhất với domain + URL rút gọn + ngày.

**Acceptance Scenarios**:

1. **Given** một tin nhắn TEXT chứa URL `https?://...`, **When** gửi đi, **Then** hệ thống tự đánh dấu tin đó là "có link" và bắt URL đầu tiên.
2. **Given** trong hội thoại có tin có link, **When** mở panel, **Then** section "Link" hiển thị 5 link gần nhất.
3. **Given** mỗi item link, **When** render, **Then** hiển thị: domain (vd `github.com`), URL rút gọn (max ~40 ký tự), ngày gửi.
4. **Given** chưa có link nào, **When** render section, **Then** empty state "Chưa có Link được chia sẻ trong hội thoại này".
5. **Given** có nhiều hơn 5 link, **When** tap "Xem tất cả", **Then** screen paginated.
6. **Given** ở list link, **When** tap một item, **Then** mở URL ở browser bên ngoài (hoặc tab mới trên web).
7. **Given** một tin chỉ có text "Hello", **When** gửi, **Then** KHÔNG xuất hiện ở section Link.
8. **Given** một tin có cả ảnh + caption chứa URL, **When** gửi, **Then** xuất hiện ở CẢ section Media và section Link.

---

### Edge Cases

- **Conversation vừa tạo, không có tin nào**: Cả 3 section (Media/File/Link) đều hiển thị empty state. Pin/Mute vẫn hoạt động bình thường.
- **Mute đã hết hạn** (vd mute 1 giờ, qua 1 giờ): Hệ thống tự coi như unmuted (`muted_until <= now()`). Client không cần gọi lại API, chỉ cần so sánh client-side khi render badge mute.
- **Pin nhưng peer đã xoá tài khoản** (user soft-deleted): Conversation vẫn pin được, header hiển thị "Người dùng không còn tồn tại" thay cho tên + avatar mặc định.
- **Mạng yếu/lỗi khi pin/mute**: UI optimistic — thay đổi ngay, nếu API lỗi thì rollback + toast "Không thể cập nhật, thử lại".
- **Tin nhắn đã bị recall (`recalled_at` != null)**: Loại khỏi cả 3 section Media/File/Link.
- **Tin nhắn đã bị "Hide for me" (per-user-hide)**: Loại khỏi 3 section đối với người đã hide (nếu cơ chế hide đã có), tôn trọng visibility hiện hành.
- **URL trong text bị chứa trong code-block** (vd ` ```\nhttps://foo.com\n``` `): Vẫn được bắt — quy tắc đơn giản, không phân tích markdown.
- **Nhiều URL trong một tin**: Tin đó xuất hiện ở Link section **một lần** (đại diện bằng URL đầu tiên `first_url`).
- **Đổi từ portrait sang landscape trên tablet** (chuyển breakpoint): Panel chuyển giữa fullscreen route ↔ side-by-side. State (section đang collapse, scroll position) không cần persist.
- **Tap "Tạo nhóm" lần thứ 2**: Toast "Sắp ra mắt" có debounce, không spam.

---

## Requirements *(mandatory)*

### Functional Requirements

**Khung panel & điều hướng**

- **FR-001**: Hệ thống PHẢI cho phép người dùng mở panel "Thông tin hội thoại" từ một DM 1-1 bằng một thao tác duy nhất (tap icon trên AppBar của ChatScreen).
- **FR-002**: Panel PHẢI responsive: trên màn rộng (≥1024px) hiển thị side-by-side cố định bên phải ChatScreen; trên màn nhỏ hơn hiển thị fullscreen có nút back.
- **FR-003**: Người dùng PHẢI có thể đóng panel bằng cùng nút đã mở nó (toggle), hoặc nút back (mobile).
- **FR-004**: Mỗi section (Header, Quick Actions, Ảnh/Video, File, Link) PHẢI hiển thị dưới dạng Card phân tách rõ với header có thể collapse/expand (trừ Header và Quick Actions luôn hiện).

**Header hồ sơ**

- **FR-005**: Header PHẢI hiển thị avatar (lớn, hình tròn), tên hiển thị, @username, và trạng thái online (chỉ khi data sẵn có).
- **FR-006**: Header PHẢI render icon "bút chì" (đổi tên gợi nhớ) ở trạng thái **disabled** với tooltip/toast "Sắp ra mắt" khi tap (feature 016 sẽ kích hoạt).

**Quick Actions**

- **FR-007**: Hàng action PHẢI có đúng 3 nút tròn cạnh nhau, theo thứ tự: Tắt thông báo, Ghim hội thoại, Tạo nhóm trò chuyện.
- **FR-008**: Nút "Ghim hội thoại" PHẢI là toggle (on/off). Khi on, conversation tương ứng được pin cho người dùng hiện tại (per-user); khi off, pin bị huỷ.
- **FR-009**: Khi pin/unpin, hệ thống PHẢI cập nhật thứ tự danh sách conversations: pinned trên cùng (sort `pinned_at` DESC), phần còn lại sort `last_message_at` DESC.
- **FR-010**: Nút "Tắt thông báo" PHẢI mở bottom sheet với 4 thời lượng: 1 giờ, 4 giờ, 8 giờ, "Đến khi mở lại" (vĩnh viễn).
- **FR-011**: Khi conversation đang mute, bottom sheet PHẢI hiển thị thêm option "Bỏ tắt thông báo" ở cuối.
- **FR-012**: Khi mute hiệu lực, ConversationListItem tương ứng PHẢI hiển thị icon mute (chuông gạch) ở vị trí trailing, và badge unread (nếu có) bị grey-out.
- **FR-013**: Khi `muted_until <= now()`, hệ thống PHẢI coi conversation là không mute (không cần gọi unmute thủ công).
- **FR-014**: Nút "Tạo nhóm trò chuyện" PHẢI ở trạng thái disabled hoặc on-tap hiển thị thông báo "Sắp ra mắt" — KHÔNG dẫn tới hành động nào khác ở feature 013.

**Ảnh / Video Section**

- **FR-015**: Section "Ảnh/Video" PHẢI hiển thị tối đa 8 thumbnail mới nhất theo `created_at` DESC, layout lưới 4 cột × 2 hàng.
- **FR-016**: Thumbnail là video PHẢI có icon play overlay phân biệt với ảnh tĩnh.
- **FR-017**: Khi không có ảnh/video, section PHẢI hiển thị empty state "Chưa có Ảnh/Video được chia sẻ trong hội thoại này".
- **FR-018**: Khi tổng số ảnh/video > 8, nút "Xem tất cả" PHẢI khả dụng và mở screen browse paginated theo cursor `created_at`.
- **FR-019**: Tap thumbnail PHẢI mở viewer của tin nhắn gốc (reuse hành vi tap message bubble hiện có).

**File Section**

- **FR-020**: Section "File" PHẢI hiển thị tối đa 5 file gần nhất (`created_at` DESC). Mỗi item gồm: icon theo mime, tên file, dung lượng human-readable, ngày gửi (dd/MM).
- **FR-021**: Khi không có file, hiển thị empty state "Chưa có File được chia sẻ trong hội thoại này".
- **FR-022**: Nút "Xem tất cả" mở screen paginated khi tổng số file > 5.
- **FR-023**: Tap item file PHẢI kích hoạt hành vi mở/tải file (reuse handler hiện có).

**Link Section**

- **FR-024**: Hệ thống PHẢI tự động phát hiện URL trong tin nhắn TEXT khi gửi (regex `https?://...`) và đánh dấu tin đó là "có link" + lưu URL đầu tiên.
- **FR-025**: Section "Link" PHẢI hiển thị tối đa 5 link gần nhất (`created_at` DESC). Mỗi item gồm: domain (rút từ URL), URL rút gọn (max ~40 ký tự), ngày gửi.
- **FR-026**: Khi không có link, hiển thị empty state "Chưa có Link được chia sẻ trong hội thoại này".
- **FR-027**: Nút "Xem tất cả" mở screen paginated khi tổng số link > 5.
- **FR-028**: Tap item link PHẢI mở URL ở browser/tab mới.
- **FR-029**: Một tin nhắn nhiều URL chỉ xuất hiện trong section Link **một lần** (đại diện URL đầu tiên).

**Loại trừ / dữ liệu**

- **FR-030**: Tin đã recall (`recalled_at` IS NOT NULL) PHẢI bị loại khỏi cả 3 section Media/File/Link.
- **FR-031**: Tin đã "hide for me" (nếu cơ chế đang có) PHẢI bị loại khỏi 3 section đối với người đã hide.

**Đồng bộ / Realtime**

- **FR-032**: Khi người dùng pin/mute, danh sách conversations PHẢI re-sort/re-render trong vòng 1 thao tác (không cần reload thủ công).
- **FR-033**: Khi có tin mới được gửi có chứa media/file/link, panel info đang mở (nếu cùng conversation) PHẢI cập nhật counter tương ứng trong vòng tối đa 5 giây (qua subscription realtime hoặc invalidate khi quay lại tab).

**Bảo mật / phân quyền**

- **FR-034**: Người dùng chỉ có thể xem panel info, pin, mute, và liệt kê media/file/link cho conversation mà họ là thành viên — backend PHẢI từ chối (403) nếu không phải member.
- **FR-035**: Pin và mute là per-user — thay đổi của người dùng A KHÔNG được ảnh hưởng đến người dùng B trong cùng conversation.

---

### Key Entities

- **ConversationMember (đã có, cần mở rộng)**: liên kết user ↔ conversation. Cần thêm trường thể hiện trạng thái pin (`pinned_at`) và mute (`muted_until`) — đều null nếu không kích hoạt.
- **Message (đã có, cần mở rộng)**: cần thêm hai trường phục vụ link aggregation: cờ "có chứa URL" (`has_url`) và URL đầu tiên rút trích (`first_url`). Các thuộc tính hiện có để phục vụ media/file (content_type, attachment metadata, sticker, contact) giữ nguyên.
- **ConversationInfo (DTO)**: tổng hợp dữ liệu render header và counters (peer info, isPinned, mutedUntil, tổng số media / file / link).
- **MediaItem / FileItem / LinkItem (DTO)**: dạng row cho 3 section, lấy từ `messages` lọc theo `content_type` (IMAGE/VIDEO/FILE) hoặc `has_url=true`.

---

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Người dùng có thể mở panel info và pin một conversation trong **dưới 5 giây** sau khi bấm icon "i".
- **SC-002**: Khi pin/unpin một conversation, vị trí của nó trong danh sách phản hồi (re-sort) trong **dưới 1 giây**.
- **SC-003**: Section Ảnh/Video hiển thị 8 thumbnail gần nhất trong **dưới 1 giây** (đối với hội thoại có ≤1000 ảnh — kích thước phổ biến).
- **SC-004**: 100% tin nhắn TEXT chứa URL (theo regex `https?://...`) PHẢI hiển thị ở section Link trong vòng tối đa 5 giây sau khi gửi.
- **SC-005**: Panel responsive đúng: trên màn ≥1024px hiển thị side-by-side; trên màn <1024px hiển thị fullscreen — chuyển đổi mượt khi resize.
- **SC-006**: Khi conversation đang mute, badge unread bị grey-out và **không** có push-notification (xét theo cơ chế notification hiện có; nếu chưa có push thì chỉ verify badge).
- **SC-007**: Pin và mute là per-user: user A pin/mute không thay đổi gì với user B (verify qua integration test).
- **SC-008**: Mọi action (pin/mute/list media/list file/list link/info) PHẢI từ chối (HTTP 403) khi user không phải thành viên của conversation.
- **SC-009**: Khi rời panel và quay lại trong cùng phiên, các section đang collapse/expand giữ nguyên trạng thái (state cục bộ, không persist).
- **SC-010**: Tỉ lệ thao tác thất bại (pin/mute API trả lỗi 5xx) **< 1%** ở môi trường ổn định.

---

## Assumptions

- **A1 — Hạ tầng đã có**: Hệ thống đã có entity `Conversation`, `ConversationMember`, `Message` (với các content_type TEXT/IMAGE/VIDEO/FILE/STICKER/CONTACT) và endpoint gửi/nhận DM 1-1 hoạt động ổn định (đã có từ feature 002–012).
- **A2 — Tin có attachment**: `messages.content_type` phân biệt rõ IMAGE, VIDEO, FILE. Attachment metadata (`attachment_url`, `attachment_mime`, `attachment_size`, `attachment_name`) đã đầy đủ (V11). Sticker và Contact KHÔNG nằm trong section Media/File/Link.
- **A3 — Soft-delete**: Tin bị recall đánh dấu qua `recalled_at` (đã có).
- **A4 — Routing**: Frontend đã có `go_router` với route `/chat/:id`. Thêm sub-route `/chat/:id/info` cho mobile.
- **A5 — Centrifugo/Presence**: Trạng thái online lấy từ Centrifugo presence nếu sẵn có; nếu chưa có thì ẩn dòng status (không thêm phụ thuộc mới).
- **A6 — URL parser**: Dùng regex `https?://[^\s]+` áp dụng tại write-time trong `DmService.sendDm`. Không hỗ trợ URL không có scheme (vd `www.example.com`) — quá nhiều false positive.
- **A7 — Push notification**: Repo hiện CHƯA có hệ thống push-notification thực sự (chỉ realtime Centrifugo in-app). Mute do đó chỉ ảnh hưởng UI: ẩn badge nổi bật + không phát âm thanh (nếu sau này có). Verify thực tế trong tasks.
- **A8 — Link preview**: Feature 013 KHÔNG fetch metadata link (title, image og:image). Chỉ hiển thị domain + URL rút gọn. Link preview giàu hơn để feature sau nếu cần.
- **A9 — Pagination cursor**: Cursor là `created_at` (timestamp). Không dùng `id` vì media có thể được scroll dày đặc cùng giây.
- **A10 — Auth**: Reuse cơ chế JWT app token hiện có. Mọi endpoint mới đặt sau filter authentication.

---

## Out of Scope (feature riêng)

| Item | Lý do tách | Feature kế hoạch |
|------|-----------|------------------|
| Đổi tên gợi nhớ peer (nickname per conversation) | Cần migration + UI riêng | **016** |
| Nhắc hẹn trong hội thoại (reminder) | Cần scheduler + entity riêng | **015** |
| Tạo nhóm trò chuyện thực sự (group chat) | Scope rất lớn, ảnh hưởng cấu trúc message routing | **014** |
| Thiết lập bảo mật: tin nhắn tự xoá, mã hoá đầu cuối, chặn, báo xấu, ẩn trò chuyện | Người dùng yêu cầu loại bỏ | Sau |
| Xoá lịch sử, rời/xoá hội thoại | Không trong scope panel info | Sau |
| Tìm kiếm tin nhắn, nhảy tới ngày, scroll-to-pinned | Đã có pin riêng từ feature 003 | Sau |
| Link preview giàu (og:title, og:image) | Yêu cầu fetcher + cache | Sau (nếu cần) |
| Notification push thực sự (FCM/APNs) | Mute ở 013 chỉ ảnh hưởng UI in-app | Sau |
| Quản lý ảnh đại diện peer (xem ảnh lớn, gallery) | Đã có viewer cho image qua message bubble | Tận dụng sẵn |
