# Feature Specification: Group Chat (Nhóm trò chuyện)

**Feature Branch**: `014-group-chat`

**Created**: 2026-05-20

**Status**: Draft

**Input**: User description: "Triển khai chức năng Nhóm trò chuyện (Group Chat) — user tạo phòng nhiều thành viên, gửi tin nhắn realtime trong nhóm, quản lý thành viên (thêm/kick), phân quyền admin/member. UX lấy cảm hứng Zalo. Trả nợ cho nút 'Tạo nhóm' disabled trong feature 013 và mở khoá Giai đoạn 3 của roadmap."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Tạo nhóm và trò chuyện cơ bản (Priority: P1)

Người dùng tạo một nhóm mới với ít nhất 2 thành viên khác (tổng ≥ 3 người gồm chính mình), đặt tên cho nhóm (tuỳ chọn), và bắt đầu gửi/nhận tin nhắn realtime trong nhóm như đang chat 1-1. Tin nhắn của các thành viên khác hiển thị kèm avatar và tên người gửi để phân biệt.

**Why this priority**: Đây là MVP cốt lõi — không có nó thì "nhóm" không tồn tại. Mọi user story sau (quản lý thành viên, info panel) đều phụ thuộc việc nhóm phải gửi/nhận được tin nhắn trước.

**Independent Test**: Người dùng A đăng nhập, vào màn hình tạo nhóm, chọn user B và user C từ danh sách bạn, nhập tên "Nhóm test", bấm tạo. Kết quả: cả A/B/C đều thấy nhóm xuất hiện trong danh sách hội thoại. A gửi tin "xin chào" → B và C nhận realtime trong nhóm với tin có avatar+tên của A. B trả lời → A và C cùng nhận.

**Acceptance Scenarios**:

1. **Given** user A đã đăng nhập và có ít nhất 2 người bạn (B, C), **When** A mở màn tạo nhóm, chọn B + C, nhập tên "Nhóm dự án", và bấm "Tạo", **Then** nhóm mới xuất hiện ở đầu danh sách hội thoại của cả A/B/C với tên "Nhóm dự án" và A được gán vai trò admin.
2. **Given** nhóm vừa tạo có 3 thành viên A/B/C, **When** A gửi tin nhắn text "xin chào cả nhà" trong nhóm, **Then** B và C nhận được tin realtime trong vòng 2 giây với tin nhắn hiển thị kèm avatar và tên hiển thị của A.
3. **Given** A đang xem cuộc hội thoại nhóm với nhiều tin nhắn từ B liên tiếp, **When** màn render, **Then** chỉ tin đầu cụm của B hiển thị avatar + tên; các tin tiếp theo của B ẩn avatar/tên cho gọn.
4. **Given** user D không phải thành viên của nhóm, **When** D cố mở/gửi tin vào nhóm bằng cách bất kỳ, **Then** hệ thống từ chối và không lộ nội dung tin nhắn.
5. **Given** A tạo nhóm với tên rỗng (bỏ trống ô input), **When** lưu, **Then** tên nhóm được tự sinh từ tên hiển thị của 3 thành viên đầu, ví dụ "Alice, Bob, Carol…".

---

### User Story 2 - Quản lý thành viên và phân quyền (Priority: P2)

Người tạo nhóm (admin) có thể thêm thành viên mới, kick thành viên hiện tại, chuyển vai trò admin sang người khác, đổi tên nhóm, và xoá nhóm. Thành viên thường có thể tự rời nhóm. Khi admin cuối cùng rời nhóm, hệ thống tự động "thăng cấp" thành viên có thâm niên nhất thành admin để nhóm không bị "vô chủ".

**Why this priority**: Sau khi có nhóm hoạt động (US1), người dùng cần kiểm soát thành viên — đây là yêu cầu của hầu hết người dùng thực tế. Nhưng nó không phải MVP — nhóm có thể tồn tại tạm thời với danh sách thành viên cố định lúc tạo.

**Independent Test**: A (admin) mở danh sách thành viên nhóm, thêm D vào → D thấy nhóm xuất hiện trong danh sách hội thoại của mình, có thể chat ngay. A kick B → B không còn thấy nhóm và không gửi được tin vào nhóm nữa. A đặt C làm admin → C có quyền thêm thành viên. A rời nhóm khi là admin cuối → hệ thống auto-promote thành viên cũ nhất thành admin trước.

**Acceptance Scenarios**:

1. **Given** A là admin của nhóm có 3 thành viên, **When** A mở danh sách thành viên và bấm "Thêm thành viên" rồi chọn user D, **Then** D được thêm vào nhóm với vai trò "thành viên", D thấy nhóm xuất hiện trong danh sách hội thoại và có thể đọc tin nhắn mới từ thời điểm join (xem Assumptions về lịch sử cũ).
2. **Given** A là admin, **When** A bấm "Kick" trên user B, **Then** B bị xoá khỏi nhóm, mọi tin nhắn từ B trước đó vẫn còn trong lịch sử, và B không thể gửi tin mới vào nhóm.
3. **Given** A là admin của nhóm, **When** A đổi vai trò của C từ "thành viên" sang "admin", **Then** C có đầy đủ quyền thêm/kick thành viên, đổi tên nhóm.
4. **Given** A là admin DUY NHẤT còn lại của nhóm, **When** A bấm "Rời nhóm", **Then** hệ thống tự chuyển vai trò admin sang thành viên có ngày tham gia cũ nhất, sau đó mới gỡ A khỏi nhóm. Nhóm không bao giờ ở trạng thái "không admin".
5. **Given** A là admin, **When** A bấm "Xoá nhóm", **Then** nhóm được đánh dấu xoá-mềm (soft-delete) và ẩn khỏi danh sách hội thoại của tất cả thành viên; lịch sử tin nhắn không bị xoá vật lý.
6. **Given** thành viên B (không phải admin) cố thực hiện hành động chỉ dành cho admin (thêm thành viên, kick, đổi tên), **When** B gửi yêu cầu, **Then** hệ thống từ chối với thông báo rõ "Chỉ admin được phép thực hiện thao tác này".
7. **Given** nhóm đã có 100 thành viên, **When** admin cố thêm thành viên thứ 101, **Then** hệ thống từ chối với thông báo "Nhóm đã đạt số thành viên tối đa".

---

### User Story 3 - Xem thông tin nhóm và rời nhóm (Priority: P3)

Mọi thành viên trong nhóm có thể mở "Thông tin hội thoại" để xem: avatar nhóm, tên nhóm, số lượng thành viên, danh sách thành viên (kèm vai trò admin/member), các media/file/link đã chia sẻ. Thành viên thường có nút "Rời nhóm" để tự rời.

**Why this priority**: Đây là UX hoàn thiện — không có panel này, người dùng vẫn dùng được nhóm (US1+US2 đã đủ). Tuy nhiên đa số người dùng cần xem ai trong nhóm và rời nhóm khi không quan tâm nữa.

**Independent Test**: B (thành viên thường) mở "Thông tin hội thoại" của nhóm → thấy header avatar nhóm + tên + "5 thành viên", section Thành viên hiển thị top 5 với role badge, ba section Ảnh/File/Link reuse từ feature 013. B bấm "Rời nhóm" → xác nhận → B không còn thấy nhóm.

**Acceptance Scenarios**:

1. **Given** B là thành viên của nhóm 7 người, **When** B mở "Thông tin hội thoại", **Then** B thấy header với avatar nhóm + tên nhóm + "7 thành viên" + 4 nút quick action (Tắt thông báo / Ghim hội thoại / Thêm thành viên / Rời nhóm).
2. **Given** B là thành viên thường (không phải admin), **When** B nhìn quick actions, **Then** nút "Thêm thành viên" bị disabled (hoặc ẩn) với chỉ dẫn rằng chỉ admin được thêm.
3. **Given** B đang xem info nhóm, **When** B bấm "Xem tất cả" trên section Thành viên, **Then** mở màn hình danh sách thành viên đầy đủ với avatar, tên hiển thị, badge "Quản trị" cho admin.
4. **Given** B là admin, **When** B chạm vào tên một thành viên khác trong danh sách thành viên, **Then** hệ thống hiện menu hành động {Thăng cấp/Hạ cấp admin, Xoá khỏi nhóm}.
5. **Given** B là thành viên thường, **When** B bấm "Rời nhóm", **Then** hệ thống xác nhận và sau khi xác nhận, B bị xoá khỏi nhóm và nhóm biến mất khỏi danh sách hội thoại của B.
6. **Given** nhóm đã có ảnh/video/file/link được chia sẻ, **When** B mở info nhóm, **Then** ba section "Ảnh/Video", "File", "Link" hiển thị nội dung tương tự như cho DM 1-1 ở feature 013.

---

### User Story 4 - Hiển thị nhóm trong danh sách hội thoại (Priority: P3)

Trong danh sách hội thoại bên trái, người dùng phân biệt được "nhóm" với "DM 1-1" qua avatar nhóm (placeholder) và tên nhóm; dòng preview tin nhắn cuối cho biết ai gửi (vì nhóm có nhiều người). Pin/mute/sort/badge unread hoạt động giống DM.

**Why this priority**: Phụ thuộc US1 đã xong (nhóm tồn tại). Nếu thiếu phần này thì nhóm trông lẫn lộn với DM, gây khó đọc; nhưng app vẫn dùng được. Đây là UX polish.

**Independent Test**: Sau khi tạo nhóm và có vài tin nhắn, danh sách hội thoại hiển thị nhóm với avatar nhóm + tên nhóm + dòng preview "<tên người gửi>: <nội dung>" (nếu là tin của chính mình thì "Bạn: …"). Pin nhóm → nhóm lên đầu. Mute nhóm → biểu tượng chuông gạch.

**Acceptance Scenarios**:

1. **Given** danh sách hội thoại có cả DM và ROOM, **When** người dùng nhìn, **Then** mỗi ROOM hiển thị: avatar nhóm (placeholder generated từ tên hoặc id), tên nhóm, dòng preview "<tên người gửi cuối cùng>: <nội dung>".
2. **Given** tin cuối cùng trong nhóm là của chính người dùng đang xem, **When** preview render, **Then** prefix là "Bạn: " (không phải tên hiển thị của chính mình).
3. **Given** người dùng pin nhóm, **When** danh sách re-sort, **Then** nhóm lên đầu cùng các conversation pin khác, sort theo thời gian pin.
4. **Given** người dùng mute nhóm, **When** danh sách render, **Then** badge số tin chưa đọc bị xám đi và biểu tượng chuông gạch xuất hiện ở dòng nhóm.

---

### Edge Cases

- **Tạo nhóm với chính mình duy nhất**: Hệ thống không cho phép (yêu cầu tối thiểu 3 thành viên gồm creator).
- **Tạo nhóm với user đã bị huỷ tài khoản / không tồn tại**: Hệ thống lọc bỏ id không hợp lệ và báo lỗi nếu số thành viên hợp lệ < 3.
- **Hai user cùng tạo nhóm với cùng nhóm thành viên gần như đồng thời**: Hai nhóm riêng biệt được tạo (không deduplicate theo membership).
- **Mạng mất giữa lúc gửi tin trong nhóm**: Tin nhắn được retry không sinh duplicate nhờ idempotency theo client-side message id.
- **Admin cuối bị xoá tài khoản (admin operation từ system)**: Hệ thống chạy job tự promote thành viên cũ nhất khi phát hiện nhóm không còn admin.
- **Thành viên rời nhóm rồi được thêm lại**: Thành viên đó thấy lại lịch sử cũ kể từ ngày được thêm lại (không thấy tin trong khoảng thời gian không ở nhóm — xem Assumptions).
- **Nhóm vừa bị soft-delete bởi admin nhưng có thành viên đang mở chat**: Thành viên nhận event "nhóm đã bị xoá" và bị đẩy về danh sách hội thoại với toast thông báo.
- **Tin nhắn dài / sticker / file / ảnh / link preview trong nhóm**: Tất cả các loại tin nhắn đã hỗ trợ ở DM phải hoạt động trong nhóm mà không cần code mới (reuse).
- **Recall tin nhắn của chính mình trong nhóm**: Reuse logic recall của DM — tin nhắn bị thay thế bằng "Tin nhắn đã được thu hồi" cho mọi thành viên.
- **Forward tin từ nhóm này sang nhóm/DM khác**: Reuse logic forward — người nhận thấy tin được forward.

## Requirements *(mandatory)*

### Functional Requirements

**Tạo nhóm**

- **FR-001**: Hệ thống MUST cho phép người dùng đã đăng nhập tạo một nhóm trò chuyện mới với tối thiểu 3 và tối đa 100 thành viên (gồm cả người tạo).
- **FR-002**: Hệ thống MUST cho phép người tạo đặt tên cho nhóm; nếu để trống, tên được tự sinh từ tên hiển thị của 3 thành viên đầu tiên.
- **FR-003**: Hệ thống MUST gán vai trò "Quản trị viên" (admin) cho người tạo nhóm tại thời điểm tạo, các thành viên khác được gán vai trò "Thành viên".
- **FR-004**: Hệ thống MUST tạo nhóm một cách bất biến với một mã định danh client gửi kèm: nếu cùng một mã được gửi lại do retry mạng, hệ thống KHÔNG tạo nhóm thứ hai.
- **FR-005**: Hệ thống MUST gửi thông báo realtime tới tất cả thành viên được thêm vào nhóm (kể cả người tạo) để nhóm xuất hiện ngay trong danh sách hội thoại của họ mà không cần refresh.

**Gửi/nhận tin nhắn trong nhóm**

- **FR-006**: Thành viên nhóm MUST gửi được tin nhắn dạng text, ảnh, video, file, sticker, và danh thiếp (contact card) vào nhóm.
- **FR-007**: Hệ thống MUST phân phối tin nhắn nhóm tới TẤT CẢ thành viên hiện tại của nhóm gần như tức thời (≤ 2 giây trong điều kiện mạng bình thường).
- **FR-008**: Người không phải thành viên của nhóm MUST KHÔNG được phép gửi tin, xem lịch sử, hoặc đăng ký nhận tin realtime của nhóm. Mọi nỗ lực phải bị từ chối ở cấp máy chủ.
- **FR-009**: Hệ thống MUST hiển thị tên người gửi và avatar của họ trên mỗi tin nhắn không phải của bản thân; với chuỗi tin liên tiếp từ cùng một người gửi, chỉ tin đầu cụm hiển thị avatar/tên để tránh lặp.
- **FR-010**: Mọi hành vi đã có cho DM 1-1 (reply có quote, recall tin, forward, bookmark, hide-for-me, multi-select, link preview, markdown light) MUST hoạt động đúng trong nhóm mà không cần làm lại.

**Quản lý thành viên**

- **FR-011**: Admin MUST thêm được thành viên mới vào nhóm; nếu user đã là thành viên hoặc nhóm đã đạt 100 thành viên, thao tác bị từ chối với thông báo cụ thể.
- **FR-012**: Admin MUST kick được thành viên khác khỏi nhóm; admin KHÔNG được kick chính mình (phải dùng "Rời nhóm").
- **FR-013**: Admin MUST đổi vai trò một thành viên giữa "Quản trị viên" và "Thành viên".
- **FR-014**: Hệ thống MUST đảm bảo nhóm LUÔN có ít nhất một admin: khi admin cuối cùng rời/bị xoá tài khoản, hệ thống tự thăng cấp thành viên có thời gian tham gia cũ nhất thành admin.
- **FR-015**: Mọi thành viên MUST tự rời được nhóm bằng thao tác "Rời nhóm"; nếu thành viên đó là người cuối cùng, nhóm được xoá-mềm.
- **FR-016**: Admin MUST đổi được tên nhóm và avatar nhóm sau khi tạo.
- **FR-017**: Admin MUST xoá-mềm được nhóm; sau khi xoá-mềm, nhóm ẩn khỏi danh sách hội thoại của mọi thành viên nhưng lịch sử tin nhắn KHÔNG bị xoá vật lý.
- **FR-018**: Mọi thay đổi liên quan tới thành viên (add/kick/role) hoặc metadata (tên/avatar/xoá) MUST phát sự kiện realtime tới tất cả thành viên hiện tại của nhóm và (khi áp dụng) tới thành viên vừa được thêm.

**Thông tin nhóm & danh sách**

- **FR-019**: Mọi thành viên MUST mở được "Thông tin hội thoại" của nhóm để xem: avatar, tên nhóm, tổng số thành viên, danh sách thành viên (kèm vai trò), và các section media/file/link đã chia sẻ trong nhóm.
- **FR-020**: Trong danh sách hội thoại, nhóm phải được hiển thị với avatar nhóm + tên nhóm + dòng preview tin cuối ở dạng "<tên người gửi>: <nội dung>" (nếu người gửi là chính mình thì "Bạn: <nội dung>").
- **FR-021**: Người dùng MUST pin/unpin và mute/unmute được nhóm với các tuỳ chọn thời lượng giống DM 1-1 (đã có ở feature 013).
- **FR-022**: Sort danh sách hội thoại phải nhất quán: nhóm và DM sắp xếp chung theo (pin trước, sau đó theo thời gian tin nhắn cuối).

**Bảo mật**

- **FR-023**: Hệ thống MUST xác minh tư cách thành viên trước khi cho phép bất kỳ truy cập đọc/ghi nào liên quan tới nhóm (đọc thông tin, đọc lịch sử, gửi tin, đăng ký nhận realtime).
- **FR-024**: Chỉ admin được phép thực hiện các thao tác đặc quyền: thêm/kick thành viên, đổi vai trò, đổi tên/avatar nhóm, xoá nhóm. Người dùng không có quyền nhận thông báo lỗi rõ ràng.

### Key Entities

- **Nhóm trò chuyện (Group / Room)**: Một cuộc hội thoại có nhiều hơn 2 thành viên. Có tên, avatar, người tạo, thời điểm tạo, trạng thái (đang hoạt động / đã xoá-mềm).
- **Thành viên nhóm (Group Member)**: Liên kết giữa người dùng và nhóm. Có vai trò (Quản trị viên / Thành viên), thời điểm tham gia. Một người dùng có thể tham gia nhiều nhóm.
- **Tin nhắn nhóm (Group Message)**: Tin nhắn thuộc về một nhóm — dùng chung mô hình tin nhắn với DM (text/ảnh/file/sticker/contact/reply…), chỉ khác là conversation gắn vào trỏ tới nhóm thay vì DM.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Một người dùng tạo được nhóm với 3 thành viên và gửi được tin nhắn đầu tiên trong ≤ 60 giây kể từ khi bấm "Tạo nhóm" (mạng bình thường).
- **SC-002**: Trong điều kiện mạng bình thường, 95% tin nhắn nhóm xuất hiện trên thiết bị của các thành viên khác trong vòng 2 giây kể từ khi gửi.
- **SC-003**: Nhóm hỗ trợ tối đa 100 thành viên hoạt động đồng thời mà tất cả vẫn nhận được tin trong giới hạn SC-002.
- **SC-004**: Sau khi admin kick một thành viên hoặc soft-delete nhóm, thành viên bị ảnh hưởng KHÔNG còn nhận được bất kỳ tin nhắn nào của nhóm trong vòng 5 giây kể từ lúc thao tác thành công.
- **SC-005**: Sau khi admin cuối rời nhóm, hệ thống tự promote admin mới trong cùng giao dịch — không có khoảnh khắc nào nhóm tồn tại mà không có admin.
- **SC-006**: 100% các thao tác chỉ dành cho admin được hệ thống từ chối khi gọi bởi người dùng không có quyền, không phụ thuộc client.
- **SC-007**: Người dùng phân biệt được nhóm với DM trong danh sách hội thoại trong vòng 1 giây nhìn (qua avatar dạng nhóm, dòng preview có tên người gửi).
- **SC-008**: Trong một phiên 5 phút chat tích cực, người dùng không phải nhấn F5/refresh lần nào để thấy tin mới trong nhóm.

## Assumptions

- Tính năng nhóm dùng MÔ HÌNH ĐÃ CÓ của cuộc hội thoại (`conversation`) với enum type=`ROOM`; KHÔNG tạo bảng tin nhắn riêng cho nhóm. Mọi tin nhắn nhóm và DM dùng chung một bảng `messages` để các tính năng đã có (reply/recall/forward/bookmark/hide-for-me/sticker/contact/link-preview) tự động hoạt động.
- Khi thêm một thành viên vào nhóm đã tồn tại, thành viên đó CHỈ thấy tin nhắn từ thời điểm join trở đi (không thấy lịch sử trước đó). Quyết định này dựa trên kỳ vọng quyền riêng tư khi chat nhóm; nếu sản phẩm cần ngược lại, có thể đổi sau ở phiên bản 2.
- Avatar nhóm phase 1 dùng placeholder tự sinh (initials hoặc icon group + màu theo id nhóm). Upload avatar tùy chỉnh để feature riêng sau.
- Tên nhóm có giới hạn 100 ký tự, có thể trống lúc tạo (auto-generate).
- "Rời nhóm" của thành viên cuối cùng → soft-delete nhóm; KHÔNG cần xác nhận thêm vì nhóm đã không còn ý nghĩa.
- Soft-delete giữ lại lịch sử tin nhắn để tránh mất dữ liệu trong các trường hợp cần khôi phục (admin hỗ trợ, audit). Người dùng cuối không có UI khôi phục.
- Số thành viên tối đa 100 phản ánh giới hạn UX phase 1 (tránh quá tải UI list, push notification fan-out). Nâng giới hạn ở feature sau.
- Reaction cho tin nhắn trong nhóm: nếu mô hình dữ liệu reaction hiện tại đã gắn theo `message_id` không phụ thuộc loại conversation thì sẽ tự work; nếu không, để feature riêng.
- Mention `@member` trong nhóm KHÔNG nằm trong phạm vi 014; sẽ làm ở feature riêng sau.
- Public room / room joinable-by-link: KHÔNG nằm trong phạm vi 014 (chỉ private invite-only).
- Voice / video call nhóm: KHÔNG nằm trong phạm vi 014.
- Mã hoá đầu cuối (E2EE): KHÔNG nằm trong phạm vi 014.

## Dependencies

- Phụ thuộc feature 013 (Conversation Info Panel) — panel info, pin/mute, danh sách media/file/link đã sẵn sàng. 014 chỉ branch type DM/ROOM trên panel info.
- Phụ thuộc feature 012 (Contact Card) gián tiếp — danh sách bạn để chọn thành viên có thể reuse UserSearch.
- Phụ thuộc kiến trúc realtime Centrifugo + JWT app token đã có.
- Phụ thuộc data model `conversations` + `conversation_members` đã tồn tại; chỉ cần mở rộng cột (không tạo bảng mới).
