# Feature Specification: Màn chi tiết bình chọn trong nhóm chat

**Feature Branch**: `026-room-poll`

**Created**: 2026-07-29

**Status**: Draft

**Input**: User description: "Bình chọn (poll) trong nhóm chat — tạo poll như một tin nhắn trong room, thành viên vote, xem kết quả realtime, và màn 'Chi tiết bình chọn' nhóm người vote theo từng lựa chọn (sắp xếp giảm dần theo số phiếu, lưới 2 cột avatar + tên), tham chiếu UX của Zalo."

## Bối cảnh — feature này mở rộng cái gì

Tính năng bình chọn **đã tồn tại** trong sản phẩm (làm ở feature 012): người dùng tạo bình chọn từ menu "+", bình chọn hiển thị như một tin nhắn trong hội thoại, thành viên chạm vào phương án để bỏ phiếu, kết quả cập nhật realtime cho mọi người, mỗi phương án có thanh tỉ lệ và số phiếu.

Phần **chưa có** là khả năng trả lời câu hỏi *"ai đã chọn phương án nào"*. Hiện tại dưới mỗi phương án chỉ là một hàng ảnh đại diện chung chung (hình người màu, không phải ảnh thật, không có tên), tối đa 6 ảnh rồi "+N" — người xem không biết cụ thể ai đã bỏ phiếu, và không có lối vào nào để xem đầy đủ.

Feature này bổ sung **màn "Chi tiết bình chọn"** và làm cho danh tính người bỏ phiếu hiển thị đúng.

## Clarifications

### Session 2026-07-29

- Q: Màn chi tiết bình chọn hiển thị dưới dạng nào? → A: Bottom sheet trên mobile / hộp thoại trên màn hình rộng, theo đúng pattern danh sách người đang dùng trong ứng dụng; nút quay lại đưa về tầng bình chọn, nút đóng thoát cả hai tầng.
- Q: Lối vào màn chi tiết đặt ở đâu? → A: Chạm vào hàng ảnh đại diện người bỏ phiếu (hoặc "+N") dưới mỗi phương án; màn chi tiết mở ra và cuộn thẳng tới nhóm của phương án vừa chạm. Không dùng nút "Xem chi tiết" riêng.
- Q: Người bỏ phiếu trong mỗi nhóm sắp xếp theo thứ tự nào? → A: Theo thời gian bỏ phiếu tăng dần (vote trước đứng trước), riêng bản thân người đang xem luôn đứng đầu nhóm mà mình có mặt.
- Q: Người đã bỏ phiếu rồi rời nhóm thì hiển thị thế nào? → A: Vẫn hiện trong danh sách với nhãn "Người dùng đã rời nhóm" và ảnh thay thế xám, giữ nguyên số phiếu — không đổi hợp đồng API, không xoá phiếu.
- Q: Có bỏ phiếu được ngay trong màn chi tiết không? → A: Không — màn chi tiết chỉ để xem. Muốn đổi phiếu thì quay lại tầng bình chọn.

### Session 2026-07-29 (đợt 2 — bám giao diện Zalo)

Khách yêu cầu giao diện giống Zalo. Đối chiếu ảnh tham chiếu (bản Zalo PC) dẫn tới các sửa đổi sau:

- Q: Giữ hay bỏ nhóm "Chưa bình chọn"? → A: **Bỏ** — Zalo không có nhóm này. Gỡ FR-017/018/019 cùng các kịch bản, edge case và mã đã viết.
- Q: Bỏ phiếu ngay khi chạm phương án, hay qua hộp thoại có nút xác nhận? → A: **Qua hộp thoại**, đúng Zalo. Thẻ trong khung chat trở thành chỉ đọc; hệ quả là rủi ro "chạm nhầm làm đổi phiếu" biến mất.
- Q: Lối vào màn chi tiết? → A: **Liên kết số người đã bình chọn** ở đầu thẻ và trong hộp thoại bỏ phiếu — thay cho hàng ảnh đại diện dưới từng phương án. Bỏ luôn việc cuộn sẵn tới nhóm của phương án vừa chạm (FR-001a cũ) vì không còn ngữ cảnh phương án.
- Q: Bố cục danh sách người trong màn chi tiết? → A: **Một cột** (FR-006), không phải lưới 2 cột.
- Q: Phạm vi đợt này? → A: Re-skin ba tầng + menu ngữ cảnh (ghim, chia sẻ dùng cơ chế sẵn có). Chip hệ thống vòng đời bình chọn và "thêm phương án sau khi tạo" tách sang feature riêng.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Xem ai đã chọn phương án nào (Priority: P1)

Một thành viên trong nhóm nhìn thấy bình chọn "Đi đâu ăn trưa?" với 4 phương án. Họ muốn biết cụ thể những ai đã chọn "Quán A" để quyết định theo. Họ mở màn chi tiết bình chọn và thấy danh sách người bỏ phiếu được gom theo từng phương án, phương án nhiều phiếu nhất nằm trên cùng, mỗi người hiện ảnh đại diện thật và tên hiển thị.

**Why this priority**: Đây là toàn bộ giá trị của feature. Không có màn này, câu hỏi "ai chọn gì" không trả lời được — mà đó chính là lý do người ta mở bình chọn ra xem lần thứ hai.

**Independent Test**: Tạo bình chọn trong nhóm có ≥4 thành viên, cho nhiều người bỏ phiếu vào các phương án khác nhau, mở màn chi tiết và kiểm tra: nhóm đúng người vào đúng phương án, thứ tự giảm dần theo số phiếu, tên và ảnh đại diện đúng người.

**Acceptance Scenarios**:

1. **Given** một bình chọn có 4 phương án với số phiếu lần lượt 4, 3, 2, 1, **When** người dùng mở màn chi tiết, **Then** bốn nhóm hiển thị theo thứ tự phiếu giảm dần, mỗi tiêu đề nhóm gồm tên phương án và số phiếu trong ngoặc.
2. **Given** một phương án có 3 người bỏ phiếu, **When** người dùng xem nhóm đó, **Then** hiển thị đúng 3 người với ảnh đại diện thật và tên hiển thị của họ, xếp thành danh sách một cột.
3. **Given** một phương án chưa ai bỏ phiếu, **When** người dùng mở màn chi tiết, **Then** phương án đó không xuất hiện trong màn chi tiết (nhưng vẫn hiển thị bình thường trong bình chọn ở khung chat).
4. **Given** người dùng đang ở màn chi tiết, **When** một thành viên khác bỏ phiếu, **Then** màn chi tiết cập nhật danh sách trong vòng vài giây mà người dùng không cần thao tác gì.
5. **Given** người dùng mở màn chi tiết từ hộp thoại bỏ phiếu, **When** họ chạm nút quay lại, **Then** quay về hộp thoại bỏ phiếu; **When** họ chạm nút đóng, **Then** đóng cả hai tầng về khung chat.
6. **Given** người dùng đang xem thẻ bình chọn trong khung chat, **When** họ chạm liên kết số người đã bình chọn, **Then** màn chi tiết mở ra.

---

### User Story 2 - Nhận ra người quen ngay trên thẻ bình chọn (Priority: P2)

Ở ngay thẻ bình chọn trong khung chat, người dùng lướt qua và nhận ra khuôn mặt quen thuộc ở từng phương án mà không cần mở màn chi tiết.

**Why this priority**: Cải thiện lớn về mặt nhận diện với chi phí nhỏ, nhưng bình chọn vẫn dùng được nếu chưa có — người dùng luôn có thể mở màn chi tiết (P1) để biết chính xác.

**Independent Test**: Cho vài thành viên có ảnh đại diện bỏ phiếu, xem thẻ bình chọn trong khung chat và kiểm tra ảnh hiển thị là ảnh thật của họ chứ không phải hình người chung chung.

**Acceptance Scenarios**:

1. **Given** ba thành viên đã bỏ phiếu cho một phương án và họ đều có ảnh đại diện, **When** người dùng xem thẻ bình chọn, **Then** ảnh đại diện thật của họ hiển thị bên trong khối phương án, sát mép phải.
2. **Given** một người bỏ phiếu chưa đặt ảnh đại diện, **When** hiển thị, **Then** dùng ảnh thay thế mặc định (chữ cái đầu của tên) thay vì biểu tượng người chung chung.
3. **Given** một phương án có nhiều người bỏ phiếu hơn sức chứa của khối, **When** người dùng xem, **Then** phần dư được cắt bớt gọn gàng, không tràn khối và không đẩy số phiếu lệch chỗ.

---

### User Story 4 - Hành động nhanh trên thẻ bình chọn (Priority: P2)

Người dùng mở menu ngữ cảnh của thẻ bình chọn để bỏ phiếu, xem chi tiết, ghim bình chọn lên đầu hội thoại, hoặc chia sẻ sang nhóm khác — không phải tìm từng lối vào riêng.

**Why this priority**: Hai trong bốn hành động (ghim, chia sẻ) dùng lại cơ chế đã có sẵn nên chi phí thấp; nhưng bình chọn vẫn dùng được đầy đủ nếu chưa có menu.

**Independent Test**: Mở menu trên thẻ bình chọn, thử lần lượt bốn mục và kiểm tra mỗi mục dẫn đúng nơi.

**Acceptance Scenarios**:

1. **Given** người dùng mở menu trên thẻ bình chọn, **When** menu hiện ra, **Then** có đủ bốn mục: bỏ phiếu, xem chi tiết, ghim/bỏ ghim, chia sẻ.
2. **Given** bình chọn chưa được ghim, **When** người dùng chọn mục ghim, **Then** tin nhắn chứa bình chọn được ghim và nhãn mục đổi thành "Bỏ ghim bình chọn".
3. **Given** người dùng chọn mục chia sẻ, **When** hộp chọn hội thoại hiện ra, **Then** chọn một nhóm sẽ chuyển tiếp bình chọn sang nhóm đó.

---

### User Story 3 - Hiểu đúng con số khi được chọn nhiều phương án (Priority: P3)

Với bình chọn cho phép chọn nhiều phương án, tổng số phiếu của các phương án lớn hơn số người tham gia. Người dùng cần hiểu con số nào là "lượt chọn" và con số nào là "số người".

**Why this priority**: Chỉ ảnh hưởng bình chọn cho phép chọn nhiều — một phần nhỏ trường hợp sử dụng, và hiện tại con số vẫn đúng, chỉ là dễ gây hiểu nhầm.

**Independent Test**: Tạo bình chọn cho phép chọn nhiều, cho 3 người bỏ tổng cộng 7 lượt chọn, kiểm tra màn chi tiết phân biệt rõ "7 lượt chọn" và "3 người tham gia".

**Acceptance Scenarios**:

1. **Given** một bình chọn cho phép chọn nhiều với 3 người bỏ tổng 7 lượt, **When** người dùng mở màn chi tiết, **Then** phần đầu màn nêu rõ cả số người tham gia và tổng số lượt chọn.
2. **Given** một người chọn 2 phương án, **When** người dùng xem màn chi tiết, **Then** người đó xuất hiện ở cả hai nhóm phương án tương ứng.

---

### Edge Cases

- **Chưa ai bỏ phiếu**: màn chi tiết hiển thị trạng thái rỗng có nội dung giải thích ("Chưa có ai bình chọn"), không phải màn trắng.
- **Bằng phiếu**: hai phương án cùng số phiếu phải giữ thứ tự ổn định (theo thứ tự phương án lúc tạo bình chọn), không được đảo chỗ mỗi lần có phiếu mới.
- **Người bỏ phiếu đã rời nhóm**: vẫn hiển thị phiếu của họ, tên hiển thị lấy được đến đâu dùng đến đó, không làm hỏng danh sách.
- **Tên hiển thị quá dài**: cắt bớt gọn gàng trong ô lưới, không tràn hoặc xuống dòng vô hạn.
- **Bình chọn có nhiều người bỏ phiếu** (nhóm lớn): màn chi tiết vẫn cuộn mượt và mở nhanh.
- **Ký tự đặc biệt / biểu tượng cảm xúc trong tên phương án**: hiển thị đúng, kể cả biểu tượng cờ vùng lãnh thổ mà phông chữ hệ thống thường không vẽ được.
- **Bình chọn đã đóng**: màn chi tiết vẫn xem được đầy đủ, chỉ không bỏ phiếu thêm được.
- **Mất kết nối khi đang mở màn chi tiết**: hiển thị dữ liệu gần nhất, tự cập nhật lại khi có kết nối trở lại.
- **Chính mình trong danh sách**: nhận ra được ngay đâu là mình.
- **Huỷ hộp thoại bỏ phiếu giữa chừng**: mọi lựa chọn vừa tick trong hộp thoại bị bỏ, phiếu trên máy chủ không đổi.
- **Bình chọn đã đóng**: nút hành động chính vô hiệu hoá, mục "bỏ phiếu" trong menu cũng vô hiệu hoá; xem chi tiết vẫn được.
- **Ghim bình chọn rồi tin nhắn bị thu hồi**: xử lý như mọi tin nhắn bị ghim khác, không có nhánh riêng cho bình chọn.

## Requirements *(mandatory)*

### Functional Requirements

**Ba tầng hiển thị** *(sửa đổi 2026-07-29 — bám giao diện Zalo theo yêu cầu khách)*

Bình chọn hiển thị qua ba tầng tách bạch, mỗi tầng một vai trò:

- **FR-030**: Tầng 1 — **thẻ bình chọn trong khung chat** MUST chỉ để xem: hiển thị câu hỏi, kiểu chọn, các phương án kèm số phiếu, và một nút hành động chính. Chạm vào phương án ở tầng này MUST KHÔNG làm thay đổi phiếu.
- **FR-031**: Tầng 2 — **hộp thoại bỏ phiếu** MUST là nơi duy nhất bỏ phiếu: người dùng chọn/bỏ chọn phương án rồi xác nhận; huỷ bỏ thì phiếu giữ nguyên như trước khi mở.
- **FR-032**: Tầng 3 — **màn "Chi tiết bình chọn"** MUST là một **trang trong cùng khung hộp thoại của tầng 2**, không phải một lớp phủ chồng lên: hàng chân (cài đặt · huỷ · xác nhận) giữ nguyên khi chuyển trang. Nút quay lại đưa về trang bỏ phiếu; nút đóng thoát cả khung về khung chat.
- **FR-032a**: Khi mở màn chi tiết thẳng từ tầng 1, khung hộp thoại MUST mở sẵn ở trang chi tiết, và nút quay lại đưa về trang bỏ phiếu của cùng bình chọn đó.

**Thẻ bình chọn trong khung chat (tầng 1)**

- **FR-033**: Thẻ MUST hiển thị dạng khối rộng nền trắng bo góc, **không có ảnh đại diện người gửi, không có giờ gửi, không có đuôi bong bóng** — khác hẳn tin nhắn thường.
- **FR-034**: Mỗi phương án MUST là một khối bo góc nền xám; phương án người xem đã chọn dùng nền xanh nhạt kèm dấu tích tròn **bên phải bên trong khối**.
- **FR-035**: Số phiếu của mỗi phương án MUST nằm **ngoài** khối phương án, canh phải.
- **FR-036**: Thẻ MUST KHÔNG hiển thị ảnh đại diện người bỏ phiếu — danh tính chỉ xuất hiện ở tầng 2 và tầng 3.
- **FR-037**: Nút hành động chính ở đáy thẻ MUST đổi nhãn theo trạng thái: chưa bỏ phiếu → "Bình chọn"; đã bỏ phiếu → "Đổi lựa chọn"; đã đóng → vô hiệu hoá.
- **FR-001**: Thẻ MUST có một liên kết dạng chữ ở đầu ghi **số người đã bình chọn** (không kèm số lượt), chạm vào mở thẳng màn chi tiết. Đây là **lối vào duy nhất** từ tầng 1.
- **FR-001c**: Khi chưa ai bỏ phiếu, liên kết này MUST hiển thị nhãn cho biết chưa có ai bình chọn và vẫn chạm được.
- **FR-046**: Dòng mô tả kiểu chọn ở tầng 1 MUST là chữ trơn, không kèm biểu tượng.

**Hộp thoại bỏ phiếu (tầng 2)**

- **FR-038**: Hộp thoại MUST hiển thị người tạo và thời điểm tạo bình chọn.
- **FR-039**: Ô chọn MUST nằm **ngoài** khối phương án, phía trái, và **luôn là hình tròn** — kể cả với bình chọn cho chọn nhiều phương án. Ô đã chọn là hình tròn đặc màu nhấn có dấu tích trắng.
- **FR-040**: Hộp thoại MUST có nút xác nhận và nút huỷ; nút xác nhận vô hiệu hoá khi người dùng chưa thay đổi lựa chọn nào.
- **FR-041**: Hộp thoại MUST chứa liên kết ghi **cả số người tham gia lẫn tổng số lượt chọn**, chạm vào chuyển sang trang chi tiết.
- **FR-047**: Ảnh đại diện người bỏ phiếu MUST hiển thị **bên trong khối phương án**, sát mép phải, trước cột số phiếu; cắt bớt khi vượt sức chứa.
- **FR-048**: Dòng mô tả kiểu chọn ở tầng 2 MUST có biểu tượng danh sách đứng trước, và có đường kẻ ngăn phía dưới.
- **FR-049**: Hộp thoại MUST có một hàng chân cố định gồm: biểu tượng cài đặt bên trái, nút huỷ và nút xác nhận bên phải, ngăn với thân bằng đường kẻ.

**Thêm phương án sau khi tạo**

- **FR-050**: Khi bình chọn cho phép, hộp thoại bỏ phiếu MUST có mục "Thêm phương án" đặt dưới danh sách phương án.
- **FR-051**: Thành viên hội thoại MUST thêm được phương án mới vào bình chọn chưa đóng, nếu người tạo đã bật cho phép.
- **FR-052**: Phương án mới MUST xếp cuối danh sách và xuất hiện realtime với mọi người đang xem.
- **FR-053**: Hệ thống MUST từ chối phương án trùng nội dung với phương án đã có (không phân biệt hoa thường, bỏ khoảng trắng thừa), và từ chối khi bình chọn đã đủ số phương án tối đa.

**Bảng cài đặt bình chọn**

- **FR-054**: Biểu tượng cài đặt ở chân hộp thoại MUST mở bảng cài đặt bình chọn.
- **FR-055**: Bảng cài đặt MUST cho người tạo bật/tắt "cho phép thành viên thêm phương án".
- **FR-056**: Bảng cài đặt MUST cho người tạo đóng bình chọn.
- **FR-057**: Người không phải người tạo MUST thấy bảng cài đặt ở dạng chỉ đọc.

**Màn chi tiết bình chọn (tầng 3)**

- **FR-002**: Màn chi tiết MUST gom người bỏ phiếu theo từng phương án — mỗi phương án là một nhóm riêng.
- **FR-003**: Các nhóm phương án MUST sắp xếp giảm dần theo số phiếu; khi bằng phiếu thì giữ thứ tự phương án gốc lúc tạo bình chọn.
- **FR-004**: Tiêu đề mỗi nhóm MUST gồm nội dung phương án và số phiếu của phương án đó.
- **FR-005**: Phương án chưa có ai bỏ phiếu MUST bị ẩn khỏi màn chi tiết, đồng thời vẫn hiển thị bình thường trong bình chọn ở khung chat.
- **FR-006**: Mỗi người bỏ phiếu MUST hiển thị kèm ảnh đại diện và tên hiển thị, xếp thành **danh sách một cột**.
- **FR-007**: Người đang xem MUST nhận ra được mục của chính mình trong danh sách.
- **FR-007a**: Trong mỗi nhóm, người bỏ phiếu MUST sắp theo thời gian bỏ phiếu tăng dần; thứ tự này phải ổn định giữa các lần mở khi dữ liệu không đổi.
- **FR-007b**: Bản thân người đang xem MUST đứng đầu nhóm mà mình có mặt.
- **FR-008**: Màn chi tiết MUST có nút quay lại (về hộp thoại bỏ phiếu) và nút đóng (thoát hẳn về khung chat) — hai nút này có tác dụng khác nhau.
- **FR-020**: Màn chi tiết MUST hiển thị dạng lớp phủ trượt từ đáy trên màn hình hẹp và dạng hộp thoại giữa màn hình trên màn hình rộng.
- **FR-021**: Màn chi tiết MUST chỉ để xem — không cho bỏ phiếu, đổi phiếu hay huỷ phiếu tại đây.
- **FR-009**: Màn chi tiết MUST cập nhật realtime khi có người bỏ phiếu, đổi phiếu hoặc huỷ phiếu, mà người xem không cần thao tác gì.
- **FR-010**: Màn chi tiết MUST xem được bởi mọi thành viên của hội thoại, kể cả người chưa bỏ phiếu.
- **FR-011**: Với bình chọn cho phép chọn nhiều phương án, màn chi tiết MUST phân biệt rõ số người tham gia và tổng số lượt chọn.
- **FR-012**: Khi chưa ai bỏ phiếu, màn chi tiết MUST hiển thị trạng thái rỗng có nội dung giải thích.
- **FR-012a**: Bảng tin hội thoại MUST hiển thị cùng một danh sách bình chọn cho mọi thành viên — KHÔNG lọc theo việc từng người đã "xoá ở phía tôi" tin chứa bình chọn, nhất quán với danh sách ghim (025/FR-010a). Bình chọn là trạng thái chung: người khác vẫn đang bỏ phiếu trong đó. Người đã ẩn tin gốc vẫn mở được màn chi tiết; chỉ thao tác nhảy tới tin trong khung chat là không tới được, khi đó áp dụng 025/FR-010b.
- **FR-012b**: Khi tin chứa bình chọn bị xoá cứng (hết thời hạn lưu), hệ thống MUST dọn luôn bình chọn, phương án và phiếu bầu của nó — không để lại bình chọn mồ côi trong bảng tin.

**Menu hành động trên thẻ bình chọn**

- **FR-042**: Thẻ bình chọn MUST có menu ngữ cảnh gồm bốn mục: bỏ phiếu, xem chi tiết, ghim/bỏ ghim bình chọn, chia sẻ vào nhóm khác.
- **FR-043**: Mục ghim MUST dùng đúng cơ chế ghim tin nhắn sẵn có, tác động lên tin nhắn chứa bình chọn; nhãn đổi giữa "Ghim bình chọn" và "Bỏ ghim bình chọn" theo trạng thái hiện tại.
- **FR-044**: Mục chia sẻ MUST dùng đúng cơ chế chuyển tiếp tin nhắn sẵn có, hỗ trợ cả người nhận là hội thoại riêng lẫn nhóm.
- **FR-045**: Menu MUST giữ đúng bốn mục như ảnh tham chiếu. Khả năng đóng bình chọn chuyển vào bảng cài đặt (FR-056) thay vì thêm mục thứ năm.

**Chip thông báo vòng đời bình chọn**

- **FR-058**: Khung chat MUST hiển thị chip thông báo ở giữa dòng thời gian cho bốn sự kiện: tạo bình chọn, bỏ phiếu, ghim/bỏ ghim, chia sẻ.
- **FR-059**: Mỗi chip MUST gồm biểu tượng riêng theo loại sự kiện, câu mô tả có tên bình chọn in đậm, và một liên kết đưa người dùng tới thẻ bình chọn tương ứng.
- **FR-060**: Chip MUST hiển thị dạng viên thuốc **nền trắng** bo tròn, căn giữa — phân biệt với chip thông báo nền xám của các sự kiện khác trong hội thoại.
- **FR-061**: Chip "đã bỏ phiếu" MUST chỉ hiển thị cho **chính người vừa bỏ phiếu**, không phát cho các thành viên khác — tránh làm ngập dòng thời gian ở nhóm đông.
- **FR-062**: Ba loại chip còn lại (tạo, ghim/bỏ ghim, chia sẻ) MUST hiển thị cho mọi thành viên hội thoại.
- **FR-063**: Chip MUST sống sót qua tải lại ứng dụng — không phải thông báo tạm thời chỉ tồn tại trong phiên.
- **FR-064**: Chip ghim/bỏ ghim MUST dùng lại dấu vết ghim sẵn có, chỉ đổi cách hiển thị khi tin được ghim là bình chọn.

**Danh tính người bỏ phiếu**

- **FR-013**: Ảnh đại diện người bỏ phiếu MUST là ảnh thật của họ; người chưa có ảnh dùng ảnh thay thế mặc định theo tên.
- **FR-014**: Hệ thống MUST hiển thị được danh tính người bỏ phiếu mà không làm chậm rõ rệt việc mở hội thoại hay mở màn chi tiết.
- **FR-015**: Người bỏ phiếu không còn trong nhóm MUST vẫn hiển thị trong nhóm phương án của họ, với nhãn "Người dùng đã rời nhóm" và ảnh thay thế trung tính.
- **FR-015a**: Số người liệt kê trong mỗi nhóm MUST luôn khớp với số phiếu ghi ở tiêu đề nhóm, kể cả khi có người bỏ phiếu đã rời nhóm.

**Hiển thị nội dung phương án**

- **FR-016**: Nội dung phương án chứa biểu tượng cảm xúc MUST hiển thị bằng đúng cơ chế mà phần còn lại của ứng dụng đang dùng cho nội dung tin nhắn — không có xử lý riêng, không có sai lệch giữa màn chi tiết và bình chọn trong khung chat.

  *Giới hạn đã biết (không thuộc phạm vi feature này)*: biểu tượng cờ vùng lãnh thổ (🏴 England/Scotland/Wales) không hiển thị đúng trên Windows và một số bản Android, do phông chữ của hệ điều hành không hỗ trợ. Việc xử lý biểu tượng cảm xúc trên toàn ứng dụng là đề mục riêng — xem [research.md](research.md) R10.

### Key Entities

- **Bình chọn**: câu hỏi, các phương án, có cho phép chọn nhiều hay không, đã đóng hay chưa, thuộc hội thoại nào. *(đã tồn tại)*
- **Phương án**: nội dung, thứ tự gốc trong bình chọn, danh sách người đã chọn. *(đã tồn tại)*
- **Phiếu bầu**: liên kết một người với một phương án. *(đã tồn tại)*
- **Người bỏ phiếu (hiển thị)**: tên hiển thị và ảnh đại diện của một người trong ngữ cảnh danh sách — được tra từ thông tin thành viên hội thoại. *(mới — góc nhìn hiển thị, không phải dữ liệu lưu trữ mới)*

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Từ bình chọn trong khung chat, người dùng biết được ai đã chọn một phương án cụ thể trong tối đa 2 thao tác.
- **SC-002**: Màn chi tiết hiển thị nội dung trong vòng 1 giây kể từ lúc mở, với bình chọn có tới 200 người bỏ phiếu.
- **SC-003**: Khi có người bỏ phiếu, màn chi tiết đang mở của người khác phản ánh thay đổi trong vòng 3 giây.
- **SC-004**: 100% người bỏ phiếu có tên hiển thị và ảnh đại diện đúng (hoặc ảnh thay thế theo tên), không còn biểu tượng người chung chung.
- **SC-005**: Thứ tự các nhóm phương án không thay đổi giữa hai lần mở liên tiếp khi dữ liệu phiếu không đổi.
- **SC-006**: Màn chi tiết chịu được 200 người bỏ phiếu — dựng xong không lỗi tràn bố cục, và cuộn không giật thấy được bằng mắt trên thiết bị tầm trung. Kiểm chứng bằng hai bước: dựng 200 người giả trong kiểm thử tự động, và cuộn tay trên dữ liệu thật.

## Assumptions

- Feature này **không** thay đổi cách tạo bình chọn, cách bỏ phiếu, hay dữ liệu bình chọn đang lưu — chỉ bổ sung cách xem kết quả.
- Danh tính người bỏ phiếu vẫn **công khai** với mọi thành viên hội thoại, đúng như hành vi hiện tại; feature này không thêm chế độ bình chọn ẩn danh.
- Màn chi tiết dùng chung cho cả nhóm và tin nhắn riêng, vì bình chọn hiện đã hỗ trợ cả hai loại hội thoại.
- Tên hiển thị và ảnh đại diện lấy từ thông tin thành viên hội thoại mà ứng dụng đã tải sẵn khi mở hội thoại; không cần nguồn dữ liệu mới.
- Ghim và chia sẻ bình chọn dùng nguyên cơ chế ghim / chuyển tiếp tin nhắn đã có, tác động lên tin nhắn chứa bình chọn — không cần endpoint riêng cho bình chọn.
- Chạm vào một người trong danh sách chưa mở hồ sơ cá nhân trong phiên bản này (giữ nhất quán với các danh sách người dùng hiện có trong ứng dụng).
- Số phiếu tối đa mỗi bình chọn nằm trong quy mô nhóm của sản phẩm (vài trăm người), không cần phân trang ở phiên bản này.

## Out of Scope

- Bình chọn ẩn danh.
- Chỉnh sửa câu hỏi hoặc sửa/xoá phương án đã có sau khi tạo (chỉ **thêm** phương án mới nằm trong phạm vi — FR-050…FR-053).
- Đổi kiểu chọn một ↔ chọn nhiều sau khi đã có phiếu.
- Bình chọn có thời hạn tự đóng.
- Xuất kết quả bình chọn.
- Thông báo đẩy khi có người bỏ phiếu.
- Xử lý hiển thị biểu tượng cảm xúc trên toàn ứng dụng (nhúng phông chữ biểu tượng màu / bộ ảnh biểu tượng đầy đủ) — cần thiết để cờ vùng lãnh thổ hiển thị đúng, nhưng ảnh hưởng toàn ứng dụng nên tách thành đề mục riêng.
