# Feature Specification: My Documents — kho lưu trữ cá nhân

**Feature Branch**: `030-my-documents`

**Created**: 2026-08-02

**Status**: Draft

**Input**: User description: "My Documents — kho lưu trữ cá nhân dạng hội thoại với chính mình (self conversation), lấy Zalo làm tham chiếu. Đợt 1: hội thoại self + lưu nội dung + kho theo tab. Đợt 2: dung lượng + màn dọn dẹp."

## Bối cảnh

Hôm nay trong app không có chỗ nào để một người cất riêng thứ của mình. Kho lưu trữ đã có, nhưng nó bị khoá trong từng hội thoại: muốn tìm lại một file, người dùng phải nhớ mình đã trao đổi nó với ai. Bookmark thì chỉ đánh dấu tại chỗ — tin gốc bị thu hồi hay hội thoại bị xoá là mất luôn. Nội dung do chính người dùng tạo ra (một ghi chú, một ảnh chụp màn hình, một file vừa tải về) thì không có đích đến nào cả.

Hệ quả: người dùng phải mượn một cuộc trò chuyện có thật để làm kho — tự gửi cho một người bạn, hoặc lập một nhóm chỉ có mình. Cả hai đều lộ nội dung riêng tư hoặc tạo rác trong danh sách hội thoại.

Tính năng này tạo cho mỗi người đúng một hội thoại đặc biệt — **My Documents** — đóng vai kho cá nhân: gửi thẳng vào đó, hoặc cất một tin nhắn bất kỳ từ hội thoại khác vào đó chỉ bằng một thao tác, rồi tìm lại theo loại nội dung. Vì nó là hội thoại, mọi thứ người dùng đã quen (soạn tin, gửi file, chuyển tiếp, tìm kiếm, kho lưu trữ) hoạt động y nguyên mà không phải học lại.

Phạm vi tài liệu này là **đợt 1**. Phần hạn mức dung lượng và màn dọn dẹp được ghi lại ở cuối để giữ mạch thiết kế, nhưng nằm ngoài phạm vi giao hàng lần này.

## Clarifications

### Session 2026-08-02

- Q: Có làm hạn mức dung lượng như Zalo không? → A: Có, bám sát Zalo (hạn mức + lưu tạm + tự hết hạn). Nhưng đợt 1 chỉ dựng tầng dữ liệu để phân loại được ngay từ lúc lưu; phần hiển thị và tự dọn thuộc đợt 2 (FR-025, FR-026).
- Q: "Lưu vào My Documents" là sao chép hay tham chiếu tới tin gốc? → A: Sao chép. Bản đã lưu sống độc lập với tin gốc (FR-008, FR-009).
- Q: Có gộp bookmark hiện có vào My Documents không? → A: Không. Hai khái niệm song song, không migrate dữ liệu cũ (FR-024).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Cất nhanh một nội dung vừa nhận (Priority: P1)

Người dùng đang đọc một hội thoại và gặp thứ cần giữ lại: một file hợp đồng, một ảnh, một địa chỉ ai đó vừa gửi. Họ mở lớp hành động của tin nhắn đó, chọn "Lưu vào My Documents", và nhận xác nhận ngắn. Nội dung xuất hiện trong kho cá nhân của họ ngay lập tức, ở mọi thiết bị đã đăng nhập. Về sau người gửi có thu hồi tin gốc hay chính người dùng có xoá cả hội thoại đó, bản đã cất vẫn còn nguyên.

**Why this priority**: Đây là lý do tồn tại của tính năng và là thao tác lặp lại nhiều nhất. Nếu chỉ làm đúng phần này thì tính năng đã dùng được thật.

**Independent Test**: Lưu một tin nhắn có file từ một hội thoại, mở My Documents ở thiết bị thứ hai xác nhận thấy nó, quay lại thu hồi tin gốc, xác nhận bản trong My Documents không đổi.

**Acceptance Scenarios**:

1. **Given** một tin nhắn văn bản trong hội thoại bất kỳ, **When** người dùng chọn "Lưu vào My Documents", **Then** hệ thống xác nhận đã lưu và nội dung xuất hiện trong My Documents mà không cần bước chọn đích nào khác.
2. **Given** một tin nhắn có tệp đính kèm đã được lưu, **When** người gửi thu hồi tin nhắn gốc, **Then** bản trong My Documents vẫn xem và tải được bình thường.
3. **Given** một tin nhắn đã được lưu, **When** người dùng lưu lại chính tin đó lần nữa, **Then** hệ thống vẫn nhận thao tác và báo đã lưu, kho có thêm một mục mới ứng với lần lưu này.
4. **Given** người dùng chưa từng mở My Documents, **When** họ lưu tin nhắn đầu tiên, **Then** kho cá nhân được tạo tự động mà không cần thao tác khởi tạo nào.

---

### User Story 2 - Tự gửi nội dung vào kho cá nhân (Priority: P1)

Người dùng mở My Documents và gửi thẳng vào đó: một dòng ghi chú, một ảnh chụp màn hình, một file vừa nhận qua email, một tin nhắn thoại. Trên máy tính, họ kéo file từ màn hình nền thả vào cửa sổ và mở lại được ngay trên điện thoại. Hội thoại này không có người nhận nào khác, nên không có thông báo đẩy, không có badge chưa đọc, và không có ai khác thấy nội dung.

**Why this priority**: Cùng cấp với US1 vì nó phục vụ nhóm nhu cầu ngược lại — đưa nội dung *từ ngoài vào*, đặc biệt là luồng máy tính → điện thoại. Không có phần này thì My Documents chỉ là nơi chứa đồ người khác gửi.

**Independent Test**: Gửi một dòng chữ và một file vào My Documents trên máy tính, mở app trên điện thoại xác nhận thấy cả hai, xác nhận không có thông báo đẩy nào được bắn ra và không có badge chưa đọc.

**Acceptance Scenarios**:

1. **Given** người dùng đang mở My Documents, **When** gửi một tin nhắn văn bản, **Then** tin xuất hiện trong dòng thời gian và đồng bộ sang thiết bị khác của chính họ.
2. **Given** người dùng gửi bất kỳ nội dung nào vào My Documents, **When** thao tác hoàn tất, **Then** không có thông báo đẩy nào được gửi tới chính họ và số chưa đọc của My Documents luôn là 0.
3. **Given** người dùng đang ở máy tính, **When** kéo một tệp từ hệ điều hành thả vào My Documents, **Then** tệp được gửi vào kho như một tin nhắn đính kèm bình thường.

---

### User Story 3 - Tìm lại theo loại nội dung (Priority: P2)

Sau vài tuần dùng, My Documents đã có hàng trăm mục. Người dùng cần tìm lại một file docx nhận tháng trước. Họ mở My Documents, chuyển sang tab lọc theo loại, và duyệt danh sách chỉ gồm file thay vì cuộn qua toàn bộ dòng thời gian. Ở tab mặc định, họ vẫn thấy đầy đủ mọi thứ theo thứ tự thời gian như một hội thoại thường.

**Why this priority**: Chỉ trở nên cần thiết khi kho đã tích tụ nội dung, nên đứng sau hai câu chuyện tạo dữ liệu. Nhưng nếu thiếu, giá trị của kho giảm nhanh theo thời gian sử dụng.

**Independent Test**: Nạp vào My Documents mỗi loại vài mục, chuyển lần lượt qua từng tab, xác nhận mỗi tab chỉ hiện đúng loại của nó và tab mặc định hiện đủ tất cả theo thời gian.

**Acceptance Scenarios**:

1. **Given** My Documents có đủ các loại nội dung, **When** người dùng mở tab mặc định, **Then** toàn bộ nội dung hiển thị theo dòng thời gian hội thoại, mới nhất ở cuối.
2. **Given** người dùng đang ở tab mặc định, **When** chuyển sang một tab loại cụ thể (ảnh/video, tệp, liên kết, văn bản), **Then** chỉ nội dung thuộc loại đó được liệt kê, kèm mốc thời gian của từng mục.
3. **Given** một tab loại chưa có nội dung nào, **When** người dùng mở tab đó, **Then** hệ thống hiện trạng thái rỗng nói rõ chưa có gì thuộc loại này, không phải màn hình trắng hay lỗi.

---

### User Story 4 - Lối vào luôn tìm thấy được (Priority: P3)

Người dùng mới nghe nói về tính năng và muốn mở nó. Trên máy tính, biểu tượng My Documents nằm cố định ở thanh điều hướng dọc, luôn ở đó bất kể danh sách hội thoại dài bao nhiêu. Trên điện thoại, My Documents nằm trong danh sách trò chuyện kèm một thẻ giới thiệu ngắn có sẵn nút ghim, để lần sau nó luôn ở trên đầu.

**Why this priority**: Không ảnh hưởng tới năng lực cốt lõi — người dùng vẫn tìm được qua ô tìm kiếm. Nhưng đây là yếu tố quyết định tính năng có được dùng lần thứ hai hay không.

**Independent Test**: Trên máy tính, xác nhận mở được My Documents từ thanh điều hướng ở mọi màn hình. Trên điện thoại, bấm nút ghim trong thẻ giới thiệu, thoát app mở lại, xác nhận My Documents nằm đầu danh sách.

**Acceptance Scenarios**:

1. **Given** người dùng đang ở bất kỳ hội thoại nào trên máy tính, **When** bấm biểu tượng My Documents ở thanh điều hướng, **Then** kho cá nhân mở ra ngay.
2. **Given** người dùng mở My Documents lần đầu trên điện thoại, **When** màn hình hiện ra, **Then** có một thẻ giới thiệu nói rõ công dụng kèm nút ghim.
3. **Given** người dùng bấm nút ghim trong thẻ giới thiệu, **When** quay lại danh sách trò chuyện, **Then** My Documents nằm trong nhóm ghim ở đầu danh sách và giữ nguyên sau khi khởi động lại app.

---

### Edge Cases

- **Lưu tin nhắn không phải nội dung thường**: tin hệ thống, nhật ký cuộc gọi, bình chọn, nhắc hẹn — lối vào "Lưu vào My Documents" không được hiển thị, giống cách các thao tác thu hồi/chuyển tiếp đang loại trừ chúng.
- **Lưu tin đã bị thu hồi**: không cho lưu; nếu người dùng đang mở lớp hành động đúng lúc tin bị thu hồi, thao tác bị từ chối với thông báo rõ ràng thay vì tạo một bản sao rỗng.
- **Tệp gốc bị dọn**: bản sao trong kho dùng chung tệp với tin gốc, nên cơ chế dọn tệp mồ côi không được xoá tệp khi vẫn còn ít nhất một nơi tham chiếu tới nó.
- **Xoá kho**: không cho xoá, không cho rời, không cho ẩn. Người dùng chỉ xoá được từng nội dung bên trong.
- **Các thao tác nhóm bên trong kho**: ghim, bình chọn, nhắc hẹn, cuộc gọi, thả cảm xúc không mở ở đợt 1 — lối vào phải không hiển thị, chứ không phải hiện rồi báo lỗi.
- **Hai thiết bị cùng khởi tạo kho một lúc**: vẫn chỉ có một kho; không có tình huống tạo trùng.
- **Kho chưa có gì**: dòng thời gian rỗng vẫn hiện thẻ giới thiệu và cho gửi ngay, không hiện lỗi.

## Requirements *(mandatory)*

### Functional Requirements

**Kho cá nhân**

- **FR-001**: Mỗi người dùng MUST có đúng một kho cá nhân My Documents, không nhiều hơn, kể cả khi nhiều thiết bị cùng khởi tạo một lúc.
- **FR-002**: Kho MUST được tạo tự động ở lần cần đến đầu tiên (mở kho, hoặc lưu nội dung vào kho), không có bước thiết lập thủ công.
- **FR-003**: Kho MUST hiển thị như một mục trong danh sách trò chuyện, với tên "My Documents", biểu tượng riêng và mô tả ngắn về công dụng.
- **FR-004**: Kho MUST không cho xoá, rời, hay ẩn khỏi danh sách; người dùng chỉ xoá được từng nội dung bên trong.
- **FR-005**: Nội dung trong kho MUST chỉ người sở hữu truy cập được, không chia sẻ, không mời thêm người.
- **FR-006**: Kho MUST luôn có số chưa đọc bằng 0 và không bao giờ sinh badge.
- **FR-007**: Hệ thống MUST không gửi thông báo đẩy cho nội dung người dùng tự đưa vào kho của chính mình.

**Lưu nội dung**

- **FR-008**: Người dùng MUST lưu được một tin nhắn từ hội thoại bất kỳ vào kho bằng một thao tác duy nhất, không qua bước chọn đích.
- **FR-009**: Nội dung đã lưu MUST tồn tại độc lập với tin gốc: tin gốc bị thu hồi, bị ẩn, hoặc cả hội thoại bị xoá đều không làm thay đổi bản đã lưu.
- **FR-010**: Hệ thống MUST không nhân bản tệp vật lý khi lưu — bản sao dùng chung tệp đã có, và tệp đó MUST không bị cơ chế dọn tệp mồ côi xoá khi vẫn còn nơi tham chiếu.
- **FR-011**: Lối vào "Lưu vào My Documents" MUST không hiển thị với tin hệ thống, nhật ký cuộc gọi, bình chọn, nhắc hẹn và tin đã thu hồi.
- **FR-012**: Người dùng MUST gửi được trực tiếp vào kho mọi loại nội dung mà app hỗ trợ trong hội thoại thường: văn bản, ảnh, video, tệp, tin nhắn thoại.
- **FR-013**: Trên máy tính, người dùng MUST kéo thả được tệp từ hệ điều hành vào kho.
- **FR-014**: Mọi thay đổi trong kho MUST đồng bộ tới các thiết bị khác của cùng người dùng theo thời gian thực.

**Duyệt và tìm lại**

- **FR-015**: Kho MUST có tab mặc định hiển thị toàn bộ nội dung theo dòng thời gian hội thoại.
- **FR-016**: Kho MUST có các tab lọc theo loại: ảnh/video, tệp, liên kết, văn bản.
- **FR-017**: Mỗi tab lọc MUST hiển thị mốc thời gian của từng mục và tải thêm được khi cuộn tới cuối.
- **FR-018**: Mỗi tab MUST có trạng thái rỗng riêng, nói rõ chưa có nội dung thuộc loại đó.
- **FR-019**: Người dùng MUST tìm kiếm được trong kho theo từ khoá, dùng chung cơ chế tìm kiếm của hội thoại thường.

**Lối vào**

- **FR-020**: Trên máy tính, kho MUST có lối vào cố định ở thanh điều hướng, dùng được từ mọi màn hình.
- **FR-021**: Trên máy tính, panel thông tin bên phải của kho MUST liệt kê ảnh/video, tệp và liên kết như với hội thoại thường.
- **FR-022**: Trên điện thoại, kho MUST hiện một thẻ giới thiệu ở đầu dòng thời gian, nêu công dụng và có sẵn nút ghim kho lên đầu danh sách.
- **FR-023**: Thẻ giới thiệu MUST vẫn hiển thị khi kho đã có nội dung, vì tần suất mở kho thấp.

**Ranh giới**

- **FR-024**: Cơ chế đánh dấu (bookmark) hiện có MUST giữ nguyên hành vi và dữ liệu; không migrate, không gộp vào My Documents.
- **FR-025**: Hệ thống MUST ghi nhận, tại thời điểm mỗi tệp được đưa vào kho, tệp đó thuộc diện lưu dài hạn hay lưu tạm thời, kèm mốc hết hạn nếu là lưu tạm.
- **FR-026**: Việc hiển thị dung lượng, tự động xoá nội dung lưu tạm khi hết hạn, và màn dọn dẹp MUST nằm ngoài đợt này (xem "Ngoài phạm vi đợt 1").
- **FR-027**: Ghim tin, bình chọn, nhắc hẹn, cuộc gọi và thả cảm xúc MUST không khả dụng bên trong kho ở đợt này, và lối vào của chúng MUST không hiển thị thay vì hiện rồi báo lỗi.

### Key Entities

- **Kho cá nhân (My Documents)**: hội thoại đặc biệt gắn với đúng một người dùng, không có thành viên khác, không xoá được. Có tên và biểu tượng cố định, khác với hội thoại 1-1 và nhóm.
- **Mục đã lưu**: một bản sao nội dung nằm trong kho, sinh ra từ thao tác lưu hoặc từ việc gửi trực tiếp. Mang thời điểm đưa vào kho, độc lập với nội dung nguồn.
- **Phân loại nội dung**: cách một mục được xếp vào ảnh/video, tệp, liên kết, văn bản hay tin nhắn thoại, quyết định nó xuất hiện ở tab nào.
- **Diện lưu trữ của tệp**: nhãn cho biết một tệp trong kho được giữ dài hạn hay chỉ tạm thời, kèm mốc hết hạn với diện tạm thời. Đợt 1 chỉ ghi nhãn; đợt 2 mới dùng để hiển thị và dọn.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Người dùng cất được một nội dung đang xem vào kho trong không quá 2 thao tác, không rời khỏi hội thoại đang đọc.
- **SC-002**: Nội dung lưu ở một thiết bị xuất hiện ở thiết bị khác của cùng người dùng trong vòng 3 giây khi cả hai đang online.
- **SC-003**: 100% nội dung đã lưu vẫn xem và tải được sau khi nguồn gốc của nó bị thu hồi hoặc bị xoá.
- **SC-004**: Người dùng tìm lại được một tệp đã lưu trong vòng 15 giây kể từ khi mở kho, với kho chứa khoảng 200 mục.
- **SC-005**: Không có thông báo đẩy nào phát sinh từ nội dung người dùng tự đưa vào kho — đo bằng 0 thông báo trên 20 lần gửi thử ở nhiều nền tảng.
- **SC-006**: Mỗi tài khoản luôn có đúng một kho sau khi khởi tạo đồng thời từ 3 thiết bị.
- **SC-007**: Người dùng mở kho lần đầu hiểu được công dụng và ghim được kho mà không cần hướng dẫn ngoài app.

## Assumptions

- Kho dùng lại toàn bộ khung hội thoại đã có (soạn tin, gửi tệp, tìm kiếm, kho lưu trữ theo loại); không dựng giao diện quản lý tệp riêng.
- Ngưỡng dung lượng cụ thể và thời hạn của nội dung lưu tạm sẽ được chốt ở đợt 2; đợt 1 chỉ cần chỗ để ghi nhãn, và mặc định mọi nội dung mới là lưu dài hạn.
- Người dùng đã đăng nhập; kho gắn với tài khoản chứ không gắn với thiết bị.
- Quy mô nội dung trong kho ở giai đoạn này là quy mô cá nhân (hàng trăm tới hàng nghìn mục), chưa cần tối ưu cho quy mô lớn hơn.
- Tên hiển thị "My Documents" giữ nguyên tiếng Anh trên mọi ngôn ngữ giao diện, theo cách Zalo đang làm.

## Ngoài phạm vi đợt 1

Ghi lại để giữ mạch thiết kế, sẽ mở thành đợt riêng:

- **Dung lượng**: hiển thị mức đã dùng, phân rã theo loại nội dung, và ngưỡng cảnh báo.
- **Nội dung lưu tạm**: tự động xoá khi hết hạn, nhãn cảnh báo trên từng mục, nhắc người dùng tải về trước khi mất.
- **Màn dọn dẹp**: chọn nhiều mục, sắp xếp theo dung lượng giảm dần, mở nội dung, nhảy về tin nhắn gốc, xoá hàng loạt.
- **Bộ sưu tập**: nhóm nội dung theo chủ đề bên trong kho — cần thiết kế lại quan hệ với thẻ phân loại và bookmark trước khi làm.
