# Feature Specification: Trình xem ảnh/video trong cửa sổ riêng (desktop)

**Feature Branch**: `038-media-viewer-window`

**Created**: 2026-09-28

**Status**: Draft

**Input**: User description: "Trình xem ảnh/video mở trong CỬA SỔ RIÊNG trên app desktop (Windows/macOS/Linux), giống Zalo PC. Phản hồi khách hàng: 'Khi mở ảnh thì Zalo mở hẳn qua 1 cửa sổ khác, mọi người quen bấm tắt ở góc phải. App mình mở ảnh trong nền app nên bấm X góc phải lại ẩn cả app'. Yêu cầu chốt: (1) chỉ dùng DUY NHẤT 1 cửa sổ xem ảnh — lần mở sau thay nội dung cửa sổ đang mở và đưa nó lên trước; (2) bấm X của cửa sổ xem ảnh chỉ đóng cửa sổ đó; (3) giữ đủ chức năng của trình xem hiện có; (4) web và mobile giữ nguyên; (5) đăng xuất/đổi tài khoản thì đóng cửa sổ xem ảnh."

## Bối cảnh

Trên app desktop, trình xem ảnh hiện là một lớp phủ bên trong cửa sổ chính. Người dùng quen Zalo PC — nơi ảnh mở trong một cửa sổ riêng — nên theo thói quen bấm nút X ở góc trên bên phải để tắt ảnh. Ở app mình nút đó là nút đóng cửa sổ chính, nên cả app bị thu xuống khay hệ thống còn ảnh vẫn mở; lần sau mở lại app vẫn thấy ảnh cũ. Tính năng này đưa trình xem ra một cửa sổ riêng để thao tác "bấm X góc phải là tắt ảnh" đúng như kỳ vọng.

## Clarifications

### Session 2026-09-28

- Q: Trong cửa sổ riêng, bấm vào ảnh/nền đen hoặc kéo dọc ảnh có còn đóng trình xem như lớp phủ cũ không? → A: Không. Trong cửa sổ riêng chỉ đóng bằng X của cửa sổ, Esc hoặc nút đóng trên thanh công cụ; bấm vào nền và kéo dọc không đóng (tránh tắt nhầm khi thao tác chuột như Zalo PC).
- Q: Cửa sổ ảnh dùng thanh tiêu đề của hệ điều hành hay tự vẽ? → A: Dùng thanh tiêu đề chuẩn của hệ điều hành (nút X đúng vị trí người dùng quen trên từng hệ: góc phải Windows/Linux, góc trái macOS); thanh công cụ bên trong trình xem bỏ nút đóng trùng lặp.
- Q: Cửa sổ ảnh có luôn nằm trên cùng (always-on-top) không? → A: Không. Là cửa sổ thường; bấm vào cửa sổ chính thì cửa sổ chính lên trước.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Xem ảnh trong cửa sổ riêng và tắt bằng nút X của cửa sổ (Priority: P1)

Trên app desktop, người dùng bấm vào một ảnh/video trong khung chat. Ảnh mở trong một cửa sổ riêng của hệ điều hành, nằm trên cửa sổ chính. Người dùng xem xong, bấm nút X ở góc cửa sổ đó: chỉ cửa sổ xem ảnh đóng, cửa sổ chat vẫn nguyên như trước khi mở ảnh.

**Why this priority**: Đây chính là phản hồi của khách hàng; không có nó thì tính năng không có giá trị.

**Independent Test**: Trên Windows, mở một ảnh trong hội thoại, bấm X của cửa sổ ảnh → cửa sổ ảnh biến mất, cửa sổ chat vẫn hiển thị, không bị thu xuống khay.

**Acceptance Scenarios**:

1. **Given** app desktop đang mở một hội thoại có ảnh, **When** người dùng bấm vào ảnh, **Then** một cửa sổ riêng xuất hiện ở phía trước, hiển thị đúng ảnh vừa bấm, và cửa sổ chính vẫn ở trạng thái cũ phía sau.
2. **Given** cửa sổ xem ảnh đang mở, **When** người dùng bấm nút X của cửa sổ đó, **Then** chỉ cửa sổ xem ảnh đóng; cửa sổ chính không bị ẩn, không bị thu nhỏ, vẫn ở đúng hội thoại.
3. **Given** cửa sổ xem ảnh đang mở, **When** người dùng bấm phím Esc, **Then** cửa sổ xem ảnh đóng giống như bấm X.
3a. **Given** cửa sổ xem ảnh đang mở, **When** người dùng bấm vào nền đen hoặc kéo dọc ảnh, **Then** cửa sổ vẫn mở.
4. **Given** cửa sổ xem ảnh đang mở, **When** người dùng bấm X của cửa sổ chính, **Then** cửa sổ chính xử lý như hiện tại (thu xuống khay) và cửa sổ xem ảnh cũng đóng theo.
5. **Given** cửa sổ xem ảnh đang mở, **When** người dùng bấm vào cửa sổ chính, **Then** cửa sổ chính lên trước và dùng được bình thường (gõ tin, chuyển hội thoại) trong khi cửa sổ ảnh vẫn mở phía sau.

---

### User Story 2 - Chỉ có một cửa sổ xem ảnh; mở ảnh khác thì thay nội dung (Priority: P1)

Khi cửa sổ xem ảnh đang mở (kể cả đang nằm phía sau cửa sổ chính hoặc đang thu nhỏ), người dùng bấm vào một ảnh khác — cùng hội thoại hay hội thoại khác. App không mở thêm cửa sổ mới mà thay nội dung cửa sổ đang có bằng ảnh vừa bấm và đưa cửa sổ đó lên trước.

**Why this priority**: Yêu cầu chốt của khách hàng; tránh rải nhiều cửa sổ ảnh trên màn hình.

**Independent Test**: Mở ảnh A, quay về cửa sổ chính, bấm ảnh B → chỉ có đúng một cửa sổ xem ảnh, đang hiển thị B và nằm phía trước.

**Acceptance Scenarios**:

1. **Given** cửa sổ xem ảnh đang hiển thị ảnh A của hội thoại X, **When** người dùng bấm ảnh B cũng thuộc hội thoại X, **Then** cửa sổ hiện ảnh B, danh sách ảnh bên cạnh là của hội thoại X, và tổng số cửa sổ xem ảnh vẫn là 1.
2. **Given** cửa sổ xem ảnh đang hiển thị ảnh của hội thoại X, **When** người dùng chuyển sang hội thoại Y và bấm một ảnh, **Then** cửa sổ hiện ảnh đó cùng danh sách ảnh của hội thoại Y, tiêu đề đổi theo Y, không còn sót ảnh của X.
3. **Given** cửa sổ xem ảnh đang bị thu nhỏ hoặc bị che, **When** người dùng bấm một ảnh bất kỳ, **Then** cửa sổ được khôi phục, đưa lên trước và nhận focus.
4. **Given** người dùng bấm liên tiếp nhiều ảnh thật nhanh, **When** các yêu cầu mở tới dồn dập, **Then** vẫn chỉ có một cửa sổ và nó hiển thị ảnh được bấm sau cùng.
5. **Given** đang phát video trong cửa sổ xem ảnh, **When** nội dung bị thay bằng ảnh/video khác, **Then** video cũ dừng phát (không còn tiếng).

---

### User Story 3 - Giữ đủ chức năng của trình xem hiện có (Priority: P2)

Mọi thao tác người dùng đang làm được trong trình xem hiện tại vẫn làm được trong cửa sổ riêng: vuốt/mũi tên chuyển ảnh, danh sách ảnh theo ngày ở cạnh phải, tự nạp thêm ảnh cũ khi cuộn tới cuối, xoay, phóng to/thu nhỏ, thả cảm xúc và xem ai đã thả, copy ảnh, copy liên kết, tải về máy, chia sẻ (chuyển tiếp), xoá ở phía tôi, thu hồi, xem tin nhắn gốc, phát video.

**Why this priority**: Không được làm mất tính năng người dùng đang quen; nhưng phần cốt lõi (US1, US2) vẫn có giá trị kể cả khi một số hành động còn thiếu.

**Independent Test**: Trong cửa sổ riêng, lần lượt thực hiện từng thao tác trong danh sách và đối chiếu kết quả với trình xem cũ.

**Acceptance Scenarios**:

1. **Given** cửa sổ xem ảnh đang mở từ khung chat, **When** người dùng thả một cảm xúc, **Then** cảm xúc hiện ngay trong cửa sổ ảnh và trên bong bóng tin ở cửa sổ chính; ngược lại cảm xúc người khác thả (realtime) cũng cập nhật trong cửa sổ ảnh.
2. **Given** cửa sổ xem ảnh đang mở, **When** người dùng chọn "Xem tin nhắn gốc", **Then** cửa sổ ảnh đóng, cửa sổ chính lên trước (kể cả khi đang ở khay), cuộn tới tin chứa ảnh và làm nổi bật tin đó.
3. **Given** cửa sổ xem ảnh đang mở, **When** người dùng chọn "Chia sẻ", **Then** cửa sổ chính lên trước và mở màn hình chọn nơi chuyển tiếp với đúng ảnh/video đó.
4. **Given** ảnh của chính mình gửi trong 24 giờ, **When** người dùng chọn "Thu hồi" và xác nhận, **Then** tin bị thu hồi ở mọi nơi và ảnh biến mất khỏi danh sách trong cửa sổ ảnh; nếu là ảnh cuối cùng thì cửa sổ ảnh đóng.
5. **Given** cửa sổ xem ảnh đang mở, **When** người dùng chọn "Xoá ở phía tôi", **Then** ảnh biến mất khỏi khung chat lẫn cửa sổ ảnh.
6. **Given** cửa sổ xem ảnh đang mở, **When** người dùng chọn "Tải về máy" hoặc "Copy hình ảnh", **Then** kết quả giống trình xem cũ (hộp thoại lưu tệp / ảnh vào clipboard) và có thông báo ngay trong cửa sổ ảnh.
7. **Given** ảnh/video mở từ panel Thông tin hoặc Kho lưu trữ, **When** cửa sổ ảnh mở, **Then** chỉ có các hành động xem được như hiện nay (không có cảm xúc, không có "Xem tin nhắn gốc").
8. **Given** một tin nhắn trong danh sách đang xem bị người gửi thu hồi từ nơi khác, **When** cửa sổ ảnh đang mở, **Then** ảnh đó không còn xem được nữa trong cửa sổ ảnh.

---

### User Story 4 - Đóng cửa sổ ảnh khi phiên làm việc kết thúc (Priority: P2)

Khi người dùng đăng xuất, đổi sang tài khoản khác, bị khoá tài khoản hoặc bị buộc đăng xuất, hoặc thoát hẳn app, cửa sổ xem ảnh đóng ngay để không còn hiển thị ảnh của phiên cũ.

**Why this priority**: Tránh lộ ảnh riêng tư của tài khoản trước cho người dùng sau trên cùng máy.

**Independent Test**: Mở ảnh, rồi đăng xuất từ cửa sổ chính → cửa sổ ảnh biến mất.

**Acceptance Scenarios**:

1. **Given** cửa sổ ảnh đang mở, **When** người dùng đăng xuất hoặc đổi tài khoản, **Then** cửa sổ ảnh đóng trước khi màn hình đăng nhập/tài khoản mới hiện.
2. **Given** cửa sổ ảnh đang mở, **When** phiên bị thu hồi từ máy chủ (khoá tài khoản, đổi mật khẩu nơi khác), **Then** cửa sổ ảnh đóng.
3. **Given** cửa sổ ảnh đang mở, **When** người dùng chọn "Thoát" từ khay hệ thống, **Then** cả app lẫn cửa sổ ảnh đều thoát, không còn tiến trình treo.

---

### User Story 5 - Web và mobile giữ nguyên (Priority: P3)

Trên web, Android, iOS, trình xem ảnh vẫn là lớp phủ trong app như hiện tại, không có gì thay đổi.

**Why this priority**: Phạm vi khách hàng phản hồi chỉ là app PC; không được làm hỏng nền tảng khác.

**Independent Test**: Mở ảnh trên web và Android → hành vi giống hệt bản trước.

**Acceptance Scenarios**:

1. **Given** app chạy trên web hoặc mobile, **When** người dùng bấm vào ảnh, **Then** trình xem mở như hiện tại trong cùng màn hình.

---

### User Story 6 - Xem nhanh tài liệu cũng trong cửa sổ riêng (Priority: P2)

Trên app PC, bấm vào tệp PDF, văn bản thuần (txt/csv/json…) hoặc Word/Excel/PowerPoint để xem nhanh thì tài liệu mở trong **cùng cửa sổ xem riêng** với ảnh (thay nội dung đang hiện), không phủ lên cửa sổ chat. Bấm X góc cửa sổ hoặc Esc chỉ tắt tài liệu.

**Why this priority**: Cùng phản hồi của khách với ảnh — màn phủ tài liệu cũ khiến nút X góc cửa sổ ẩn cả app.

**Independent Test**: Trên macOS/Windows bấm một PDF → cửa sổ xem riêng hiện PDF; bấm X → quay về khung chat, cửa sổ chat không bị ẩn.

**Acceptance Scenarios**:

1. **Given** cửa sổ xem riêng đang hiện ảnh, **When** người dùng bấm một PDF trong khung chat, **Then** cùng cửa sổ đó chuyển sang hiện PDF (không mở thêm cửa sổ).
2. **Given** người dùng đã rời hội thoại chứa tài liệu, **When** tài liệu mở trong cửa sổ riêng, **Then** hiện màn "không có quyền" như trình xem trong app.
3. **Given** app chạy trên Linux, **When** bấm tệp Word/Excel/PowerPoint, **Then** vẫn mở trình duyệt như trước (webview chưa hỗ trợ Linux); PDF và văn bản vẫn mở trong cửa sổ riêng.
4. **Given** app chạy ở máy dev (link tệp là localhost), **When** bấm tệp Office, **Then** tải tệp về như trước — Office Online không đọc được link nội bộ.

---

### Edge Cases

- Mở cửa sổ ảnh thất bại (lỗi hệ thống, thiếu tài nguyên): app phải rơi về trình xem trong cửa sổ chính như cũ để người dùng vẫn xem được ảnh, không im lặng bỏ qua.
- Người dùng tự đóng cửa sổ ảnh đúng lúc app đang gửi nội dung mới vào nó: lần mở tiếp theo phải tạo lại cửa sổ bình thường, không treo.
- Cửa sổ chính đang ẩn dưới khay khi cửa sổ ảnh yêu cầu hành động cần cửa sổ chính (xem tin gốc, chia sẻ): cửa sổ chính phải được hiện lại.
- Màn hình nhiều monitor: cửa sổ ảnh mở trên cùng màn hình với cửa sổ chính ở lần đầu; các lần sau giữ vị trí/kích thước người dùng đã chỉnh trong phiên.
- Vị trí/kích thước đã lưu nằm ngoài màn hình hiện có (rút màn hình phụ): cửa sổ phải hiện trong vùng nhìn thấy được.
- Ảnh mở từ hội thoại mà người dùng vừa bị mời ra khỏi nhóm / nhóm bị giải tán: ảnh đã tải vẫn xem được, nạp thêm ảnh cũ chỉ dừng lại, không báo lỗi chen ngang.
- Người dùng bấm "Thu hồi"/"Xoá" trong cửa sổ ảnh nhưng mạng lỗi: báo lỗi ngay trong cửa sổ ảnh, ảnh vẫn còn.
- Cửa sổ chính đang mở hộp thoại (vd xác nhận) khi cửa sổ ảnh gửi yêu cầu: yêu cầu vẫn được xử lý đúng hoặc báo lỗi, không làm treo cửa sổ nào.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Trên app desktop (Windows, macOS, Linux), mọi lối mở ảnh/video toàn màn hình (bong bóng ảnh, bong bóng video, cụm nhiều ảnh, panel Thông tin, Kho lưu trữ) MUST hiển thị trong một cửa sổ hệ điều hành riêng thay vì lớp phủ trong cửa sổ chính.
- **FR-002**: Tại mọi thời điểm MUST có tối đa một cửa sổ xem ảnh. Mở ảnh khi cửa sổ đã tồn tại MUST thay toàn bộ nội dung (ảnh, danh sách, tiêu đề, quyền hành động) của cửa sổ đó bằng nội dung mới.
- **FR-003**: Mỗi lần mở ảnh, cửa sổ xem ảnh MUST được khôi phục nếu đang thu nhỏ, đưa lên trước và nhận focus bàn phím.
- **FR-004**: Đóng cửa sổ xem ảnh (nút X trên thanh tiêu đề hệ điều hành, phím Esc) MUST chỉ đóng cửa sổ đó và KHÔNG làm thay đổi trạng thái hiển thị của cửa sổ chính. Bấm vào nền/ảnh và kéo dọc ảnh MUST không đóng cửa sổ.
- **FR-004a**: Cửa sổ xem ảnh MUST dùng thanh tiêu đề chuẩn của hệ điều hành, là cửa sổ thường (không luôn nằm trên cùng); thanh công cụ trong trình xem không có nút đóng riêng.
- **FR-005**: Khi nội dung cửa sổ xem ảnh bị thay hoặc cửa sổ đóng, video đang phát MUST dừng.
- **FR-006**: Cửa sổ xem ảnh MUST cung cấp đủ các thao tác của trình xem hiện có: chuyển ảnh (mũi tên, phím trái/phải, vuốt), danh sách ảnh theo ngày, tự nạp ảnh cũ hơn của hội thoại, xoay, phóng to/thu nhỏ, cảm xúc (thả + xem danh sách người thả), copy ảnh, copy liên kết, tải về, chia sẻ, xoá ở phía tôi, thu hồi, xem tin nhắn gốc, phát video. Tập hành động khả dụng theo từng lối mở MUST giống hiện tại.
- **FR-007**: Cảm xúc và trạng thái thu hồi/xoá MUST đồng bộ hai chiều giữa cửa sổ ảnh và cửa sổ chính: thay đổi ở nơi này hiện ở nơi kia mà không cần mở lại.
- **FR-008**: Các hành động cần cửa sổ chính ("Xem tin nhắn gốc", "Chia sẻ") MUST đưa cửa sổ chính lên trước (kể cả khi đang ở khay) rồi mới thực hiện.
- **FR-009**: Khi phiên đăng nhập kết thúc (đăng xuất, đổi tài khoản, bị thu hồi phiên) hoặc app thoát hẳn, cửa sổ xem ảnh MUST đóng.
- **FR-010**: Cửa sổ xem ảnh MUST không hiển thị hoặc giữ lại thông tin đăng nhập ngoài phạm vi cần để tải ảnh và thực hiện hành động; nó MUST không hoạt động được sau khi phiên kết thúc.
- **FR-011**: Nếu không mở được cửa sổ riêng, app MUST rơi về trình xem trong cửa sổ chính như hiện nay.
- **FR-012**: Trên web, Android, iOS hành vi trình xem MUST không đổi.
- **FR-013**: Cửa sổ xem ảnh MUST có tiêu đề nhận diện được (tên hội thoại hoặc tên người gửi), có biểu tượng app, và mở lần đầu phủ kín vùng làm việc của màn hình đang chứa cửa sổ chính (giống Zalo PC — không phụ thuộc cỡ cửa sổ chat); trong cùng phiên MUST nhớ vị trí/kích thước người dùng đã chỉnh.
- **FR-014**: Thông báo kết quả thao tác (đã copy, đã tải, lỗi) MUST hiện trong cửa sổ đang thực hiện thao tác đó.
- **FR-015**: Cửa sổ xem ảnh MUST không tạo biểu tượng khay riêng và không nhận thông báo đẩy / chuông tin nhắn — những việc đó chỉ cửa sổ chính làm.
- **FR-016**: Trên desktop, xem nhanh tài liệu (PDF, văn bản thuần; Word/Excel/PowerPoint trên macOS/Windows) MUST mở trong cùng cửa sổ xem riêng với ảnh, theo cùng quy tắc một cửa sổ / X chỉ ẩn / huỷ khi hết phiên / rơi về màn phủ khi không mở được cửa sổ.

### Key Entities

- **Phiên xem ảnh (viewer session)**: nội dung đang được cửa sổ ảnh hiển thị — danh sách mục ảnh/video, vị trí mục đang xem, tiêu đề, nguồn mở (khung chat / panel / kho), tập hành động được phép, định danh hội thoại để đồng bộ cảm xúc và nạp thêm ảnh.
- **Mục ảnh/video (gallery item)**: một tệp phương tiện gắn với một tin nhắn — id tin, người gửi (tên, ảnh đại diện), tệp đính kèm, thời điểm gửi.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% lần bấm X ở góc cửa sổ xem ảnh chỉ đóng cửa sổ ảnh; cửa sổ chính không bị ẩn trong bất kỳ lần thử nào.
- **SC-002**: Sau 20 lần mở ảnh liên tiếp (xen kẽ nhiều hội thoại), số cửa sổ xem ảnh luôn bằng 1.
- **SC-003**: Từ lúc bấm ảnh tới lúc ảnh hiện trong cửa sổ riêng: dưới 1,5 giây ở lần mở đầu tiên của phiên và dưới 0,5 giây ở các lần sau (ảnh đã có trong bộ nhớ đệm), trên máy văn phòng phổ thông.
- **SC-004**: 100% hành động trong danh sách FR-006 hoạt động trong cửa sổ riêng với kết quả giống trình xem cũ (kiểm theo checklist smoke).
- **SC-005**: Sau đăng xuất/đổi tài khoản, cửa sổ ảnh đóng trong vòng 1 giây, 100% lần thử.
- **SC-006**: Không còn phản hồi của khách hàng về việc "tắt ảnh lại ẩn cả app" sau khi phát hành.

## Assumptions

- "Tab khác" trong phản hồi của khách được hiểu là cửa sổ riêng của hệ điều hành (như Zalo PC), không phải tab trình duyệt.
- Phạm vi chỉ gồm app desktop Windows, macOS, Linux. Bản web giữ lớp phủ trong trang (mở tab trình duyệt mới sẽ mất ngữ cảnh đăng nhập và các hành động).
- Cửa sổ ảnh là cửa sổ độc lập, không phải cửa sổ modal: người dùng vẫn dùng cửa sổ chính khi cửa sổ ảnh mở. Nó không bắt buộc luôn nằm trên cùng.
- Lần đầu mở trong mỗi lần chạy app có thể chậm hơn các lần sau; sau khi người dùng đóng, lần mở sau được phép tạo lại cửa sổ.
- Vị trí/kích thước cửa sổ ảnh chỉ cần nhớ trong phiên chạy app; lưu vĩnh viễn qua các lần khởi động là tuỳ chọn.
- Không thay đổi backend; mọi dữ liệu và hành động dùng lại API hiện có.
- Không cần hỗ trợ mở nhiều ảnh song song để so sánh (chỉ một cửa sổ theo yêu cầu).
