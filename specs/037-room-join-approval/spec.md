# Feature Specification: Chế độ phê duyệt thành viên mới

**Feature Branch**: `037-room-join-approval`

**Created**: 2026-09-25

**Status**: Draft

**Input**: User description: "Chế độ phê duyệt thành viên mới cho nhóm chat (mục "Chế độ phê duyệt thành viên mới" đang hiện "Sắp có" trong tab Quản lý nhóm). Bỏ qua "Cho phép dùng link tham gia nhóm"."

## Bối cảnh

Tab "Quản lý nhóm" đã có 7 cấu hình hoạt động thật (feature 029) và mục "Chặn khỏi nhóm". Mục "Chế độ phê duyệt thành viên mới" vẫn hiện nhãn "Sắp có", không gạt được.

Hiện tại chỉ trưởng/phó nhóm được thêm người vào nhóm. Thành viên thường bấm "Thêm thành viên" chỉ nhận thông báo "chỉ quản trị viên". Trong Zalo, mọi thành viên đều thêm được người, còn chế độ phê duyệt quyết định người được thành viên thường thêm vào sẽ vào thẳng hay phải chờ trưởng/phó nhóm duyệt.

Tính năng này đưa nhóm về đúng cách hiểu của Zalo: mọi thành viên được thêm người, chế độ phê duyệt là lớp kiểm soát của trưởng/phó nhóm. Để không nhóm nào bị nới quyền âm thầm ngay khi triển khai, chế độ phê duyệt **mặc định bật cho mọi nhóm**, cả nhóm đang có lẫn nhóm tạo mới: không ai vào được nhóm mà trưởng/phó nhóm chưa đồng ý, trừ khi chính họ chủ động tắt.

"Cho phép dùng link tham gia nhóm" nằm ngoài phạm vi và tiếp tục hiện "Sắp có".

## Clarifications

### Session 2026-09-25

- Q: Khi chế độ phê duyệt tắt/bật, thành viên thường được thêm người thế nào? → A: Kiểu Zalo, mặc định BẬT. Thành viên thường luôn thêm được người; bật thì người được thêm vào hàng chờ duyệt, tắt thì vào thẳng. Mặc định bật cho mọi nhóm kể cả nhóm cũ (người dùng chốt).
- Q: Tắt chế độ phê duyệt khi còn yêu cầu đang chờ thì sao? → A: Các yêu cầu đang chờ giữ nguyên, trưởng/phó nhóm vẫn duyệt/từ chối như thường. Không tự duyệt hàng loạt: tắt công tắc không được là cách vô tình đưa cả chục người vào nhóm (FR-014).
- Q: Người được đề xuất có biết mình đang chờ duyệt không? → A: Không. Họ không thấy nhóm, không nhận thông báo cho tới khi được duyệt. Tránh người lạ nhận thông báo từ một nhóm có thể sẽ từ chối họ (FR-011).
- Q: Trưởng/phó nhóm biết có yêu cầu mới bằng cách nào? → A: Chỉ trong ứng dụng: dải báo trong khung chat nhóm và số đếm ở mục "Duyệt thành viên", cập nhật realtime. Không gửi thông báo đẩy, vì nhóm đông sẽ thành nguồn làm phiền (FR-009).
- Q: Có tin hệ thống khi bật/tắt chế độ phê duyệt không? → A: Không. Giữ nguyên nguyên tắc của 029: chỉ hai thay đổi nặng nhất (khoá gửi tin, đọc lịch sử) mới để lại dấu trong hàng tin (FR-006).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Thành viên thường đề xuất thêm người, trưởng/phó nhóm duyệt (Priority: P1)

Một thành viên thường muốn kéo đồng nghiệp vào nhóm. Họ bấm "Thêm thành viên", chọn người, xác nhận. Vì nhóm đang bật phê duyệt, người đó chưa vào nhóm ngay. Thành viên nhận thông báo "Đã gửi yêu cầu, chờ trưởng/phó nhóm duyệt". Trưởng nhóm thấy dải báo "1 yêu cầu tham gia đang chờ duyệt" trong khung chat, mở danh sách, bấm "Duyệt". Người được đề xuất vào nhóm ngay, nhóm hiện lên danh sách hội thoại của họ, cả nhóm thấy tin hệ thống ghi nhận.

**Why this priority**: Đây là toàn bộ giá trị của tính năng: mở quyền thêm người cho mọi thành viên mà trưởng/phó nhóm vẫn giữ quyền quyết định ai vào nhóm. Riêng phần này đã là một sản phẩm hoàn chỉnh.

**Independent Test**: Dùng tài khoản thành viên thường đề xuất thêm một người. Xác nhận người đó chưa thấy nhóm. Dùng tài khoản trưởng nhóm duyệt. Xác nhận người đó thấy nhóm và đọc được tin.

**Acceptance Scenarios**:

1. **Given** nhóm đang bật phê duyệt, **When** thành viên thường chọn người và xác nhận thêm, **Then** người đó chưa trở thành thành viên, thành viên đề xuất nhận thông báo đã gửi yêu cầu chờ duyệt.
2. **Given** vừa có yêu cầu mới, **When** trưởng hoặc phó nhóm đang mở nhóm, **Then** trong vài giây họ thấy dải báo số yêu cầu đang chờ mà không cần tải lại.
3. **Given** có yêu cầu đang chờ, **When** trưởng hoặc phó nhóm mở danh sách duyệt, **Then** mỗi yêu cầu hiện người được đề xuất (tên, ảnh), người đề xuất và thời điểm đề xuất.
4. **Given** có yêu cầu đang chờ, **When** trưởng hoặc phó nhóm bấm "Duyệt", **Then** người được đề xuất trở thành thành viên thường, yêu cầu biến mất khỏi danh sách, nhóm xuất hiện trong danh sách hội thoại của họ và cả nhóm thấy một tin hệ thống ghi nhận việc này.
5. **Given** có yêu cầu đang chờ, **When** trưởng hoặc phó nhóm bấm "Từ chối", **Then** yêu cầu biến mất, người được đề xuất không vào nhóm và không nhận bất kỳ thông báo nào.
6. **Given** nhóm đang bật phê duyệt, **When** trưởng hoặc phó nhóm tự thêm người, **Then** người đó vào thẳng, không qua hàng chờ (như hiện tại).
7. **Given** một thành viên thường mở màn thêm thành viên, **When** trong danh sách có người đang chờ duyệt, **Then** người đó được đánh dấu "Đang chờ duyệt" và không chọn lại được.

---

### User Story 2 - Trưởng/phó nhóm bật tắt chế độ phê duyệt (Priority: P1)

Trưởng nhóm của một nhóm nội bộ tin tưởng nhau thấy việc duyệt từng người là thừa. Họ vào "Quản lý nhóm" và tắt "Chế độ phê duyệt thành viên mới". Từ lúc đó thành viên thường thêm người là vào thẳng. Khi nhóm bắt đầu lộn xộn, họ bật lại.

**Why this priority**: Không có công tắc thì tính năng chỉ là "thành viên thường phải xin phép", thiếu một nửa lời hứa của mục trong màn hình. Công tắc cũng thay nhãn "Sắp có" bằng một cấu hình thật.

**Independent Test**: Tắt công tắc, dùng tài khoản thành viên thường thêm người, xác nhận người đó vào thẳng. Bật lại, thêm người khác, xác nhận người đó vào hàng chờ.

**Acceptance Scenarios**:

1. **Given** trưởng hoặc phó nhóm ở màn Quản lý nhóm, **When** gạt công tắc "Chế độ phê duyệt thành viên mới", **Then** cấu hình được lưu và giữ nguyên sau khi đóng mở lại, đăng xuất đăng nhập, hoặc mở trên thiết bị khác.
2. **Given** chế độ phê duyệt đã tắt, **When** thành viên thường thêm người, **Then** người đó vào nhóm ngay và tin hệ thống ghi thành viên thường là người thêm.
3. **Given** một thành viên thường đang mở màn thêm thành viên, **When** trưởng nhóm đổi trạng thái công tắc, **Then** hành vi khi họ xác nhận khớp với trạng thái mới nhất, và thông báo họ nhận nói đúng người đã vào thẳng hay đang chờ duyệt.
4. **Given** chế độ phê duyệt đang bật và còn yêu cầu đang chờ, **When** trưởng nhóm tắt công tắc, **Then** các yêu cầu đang chờ giữ nguyên, không ai tự vào nhóm, và trưởng/phó nhóm vẫn duyệt/từ chối được chúng.
5. **Given** một nhóm tạo trước khi tính năng ra đời, **When** tính năng được triển khai, **Then** nhóm đó đang ở trạng thái bật phê duyệt.
6. **Given** một thành viên thường, **When** họ mở màn Quản lý nhóm hoặc gửi yêu cầu đổi cấu hình, **Then** họ không đổi được công tắc (như 7 cấu hình còn lại).

---

### User Story 3 - Danh sách duyệt luôn khớp giữa các quản trị viên (Priority: P2)

Nhóm có một trưởng nhóm và hai phó nhóm cùng duyệt. Khi một người đã xử lý một yêu cầu, hai người còn lại thấy yêu cầu đó biến mất ngay và không thể xử lý lại theo cách mâu thuẫn.

**Why this priority**: Không có nó thì hai quản trị viên có thể một người duyệt, một người từ chối cùng một yêu cầu, hoặc số đếm "đang chờ" sai lệch giữa các máy. Nhưng tính năng vẫn dùng được với nhóm chỉ có một quản trị viên.

**Independent Test**: Mở danh sách duyệt ở hai tài khoản quản trị viên. Duyệt ở máy thứ nhất, xác nhận máy thứ hai thấy yêu cầu biến mất. Nếu máy thứ hai bấm trước khi kịp cập nhật, nó nhận thông báo yêu cầu đã được xử lý.

**Acceptance Scenarios**:

1. **Given** hai quản trị viên cùng mở danh sách duyệt, **When** một người duyệt hoặc từ chối một yêu cầu, **Then** yêu cầu biến mất ở máy người kia trong vài giây, số đếm cập nhật theo.
2. **Given** một yêu cầu vừa được người khác xử lý, **When** quản trị viên còn lại bấm duyệt hoặc từ chối yêu cầu đó, **Then** hệ thống báo yêu cầu đã được xử lý và không thay đổi kết quả trước đó.
3. **Given** một phó nhóm vừa bị hạ xuống thành viên thường, **When** họ bấm duyệt từ màn hình đã mở sẵn, **Then** hệ thống từ chối.

---

### Edge Cases

- **Đề xuất trùng**: Người đã đang chờ duyệt được đề xuất lại (bởi cùng hoặc khác thành viên). Không tạo yêu cầu thứ hai, yêu cầu gốc và người đề xuất gốc giữ nguyên.
- **Đề xuất người đã là thành viên**: Bị loại khỏi yêu cầu. Nếu toàn bộ người được chọn đều đã là thành viên hoặc đã chờ duyệt thì báo lỗi rõ ràng.
- **Đề xuất người bị chặn khỏi nhóm**: Thành viên thường không đề xuất được người bị chặn. Lời từ chối không tiết lộ người đó bị chặn (danh sách chặn chỉ trưởng/phó thấy). Trưởng/phó nhóm tự thêm người bị chặn thì giữ như hiện tại: bỏ chặn và thêm thẳng.
- **Chặn người đang chờ duyệt**: Chặn một người khỏi nhóm thì huỷ luôn yêu cầu đang chờ của người đó.
- **Nhóm đầy**: Yêu cầu đang chờ không tính vào sĩ số. Duyệt khi nhóm đã đủ số thành viên tối đa thì bị từ chối kèm lý do, yêu cầu vẫn nằm trong danh sách. Đề xuất khi nhóm đã đầy thì bị từ chối ngay.
- **Người đề xuất rời hoặc bị mời ra khỏi nhóm trước khi được duyệt**: Yêu cầu vẫn giữ. Quyết định là của trưởng/phó nhóm, danh sách vẫn hiện tên người đề xuất.
- **Tài khoản được đề xuất bị khoá hoặc không còn tồn tại**: Không duyệt được, trưởng/phó nhóm vẫn từ chối được để dọn danh sách. Không đề xuất được tài khoản đã khoá.
- **Nhóm bị giải tán**: Mọi yêu cầu đang chờ bị huỷ theo.
- **Người được duyệt từng bị mời ra (không bị chặn)**: Được đề xuất lại bình thường.
- **Lịch sử tin nhắn**: Thời điểm tham gia của người được duyệt là lúc duyệt, không phải lúc đề xuất. Cấu hình "Cho phép thành viên mới đọc tin nhắn gần nhất" (029) tính theo mốc đó.
- **Đề xuất nhiều người một lần**: Mỗi người thành một yêu cầu riêng, duyệt/từ chối riêng. Thông báo cho người đề xuất nói rõ bao nhiêu người vào thẳng, bao nhiêu người chờ duyệt, bao nhiêu người bị loại.
- **Thiết bị chưa cập nhật bản mới**: Thành viên thường dùng bản cũ vẫn thấy "chỉ quản trị viên được thêm" và không thêm được. Không có đường nào để bản cũ đưa người vào nhóm vượt qua phê duyệt.
- **Bản cũ của trưởng/phó nhóm lưu cấu hình**: Lưu 7 cấu hình từ bản cũ (không biết cờ phê duyệt) không được âm thầm tắt chế độ phê duyệt.

## Requirements *(mandatory)*

### Functional Requirements

**Cấu hình**

- **FR-001**: Mỗi nhóm MUST có cấu hình "Chế độ phê duyệt thành viên mới" (bật/tắt), lưu bền và đồng bộ tới mọi thiết bị như 7 cấu hình của 029.
- **FR-002**: Giá trị mặc định MUST là bật cho nhóm tạo mới, và MUST là bật cho mọi nhóm đã tồn tại lúc triển khai.
- **FR-003**: Chỉ trưởng và phó nhóm MUST đổi được cấu hình này. Mọi thành viên đọc được nó.
- **FR-004**: Đổi cấu hình MUST đẩy tới mọi thành viên đang mở nhóm trong vài giây mà không cần tải lại.
- **FR-005**: Lưu cấu hình từ một phiên bản ứng dụng không biết cờ phê duyệt MUST NOT làm đổi giá trị cờ này.
- **FR-006**: Bật/tắt chế độ phê duyệt MUST NOT sinh tin hệ thống trong hàng tin.

**Thêm thành viên**

- **FR-007**: Mọi thành viên nhóm (không chỉ trưởng/phó) MUST thêm được người vào nhóm.
- **FR-008**: Khi thành viên thường thêm người:
  - chế độ phê duyệt bật → mỗi người được chọn thành một yêu cầu đang chờ, chưa là thành viên;
  - chế độ phê duyệt tắt → người được chọn vào thẳng nhóm như trưởng/phó nhóm thêm.
- **FR-008a**: Khi trưởng hoặc phó nhóm thêm người, người đó MUST vào thẳng bất kể chế độ phê duyệt.
- **FR-008b**: Người đề xuất MUST nhận phản hồi nói rõ ai đã vào thẳng và ai đang chờ duyệt.
- **FR-008c**: Màn thêm thành viên MUST đánh dấu người đang chờ duyệt và không cho chọn lại họ.

**Hàng chờ duyệt**

- **FR-009**: Trưởng và phó nhóm MUST thấy số yêu cầu đang chờ: một dải báo trong khung chat nhóm (chỉ hiện khi có yêu cầu) và số đếm ở mục "Duyệt thành viên" trong Quản lý nhóm. Cả hai cập nhật realtime. Thành viên thường MUST NOT thấy chúng.
- **FR-010**: Danh sách duyệt MUST hiện với mỗi yêu cầu: người được đề xuất (tên hiển thị, ảnh đại diện), người đề xuất, thời điểm đề xuất. Yêu cầu cũ nhất ở trên.
- **FR-011**: Người được đề xuất MUST NOT thấy nhóm, tin nhắn của nhóm hay nhận thông báo gì từ nhóm cho tới khi được duyệt.
- **FR-012**: Trưởng hoặc phó nhóm duyệt một yêu cầu → người được đề xuất MUST trở thành thành viên thường, được xử lý như người mới được thêm (xuất hiện trong danh sách hội thoại, nhận tin mới, nhận thông báo đẩy như thành viên). Hàng tin nhóm MUST có tin hệ thống nêu người được thêm, người đề xuất và người duyệt.
- **FR-013**: Trưởng hoặc phó nhóm từ chối một yêu cầu → yêu cầu MUST bị xoá, người được đề xuất không vào nhóm. Không ai nhận thông báo và hàng tin không có tin hệ thống.
- **FR-014**: Tắt chế độ phê duyệt MUST NOT tự duyệt yêu cầu đang chờ. Trưởng/phó nhóm vẫn xử lý được chúng, và mục "Duyệt thành viên" vẫn hiện khi còn yêu cầu dù công tắc đã tắt.
- **FR-015**: Mỗi yêu cầu MUST chỉ được xử lý một lần. Duyệt hoặc từ chối một yêu cầu đã được xử lý MUST trả lời "yêu cầu đã được xử lý" và không đổi kết quả trước đó.
- **FR-016**: Mỗi người MUST có tối đa một yêu cầu đang chờ trong một nhóm.

**Ràng buộc**

- **FR-017**: Thành viên thường MUST NOT đề xuất hoặc thêm thẳng người đang bị chặn khỏi nhóm. Lời từ chối MUST NOT tiết lộ lý do là bị chặn.
- **FR-018**: Chặn một người khỏi nhóm MUST huỷ yêu cầu đang chờ của người đó. Giải tán nhóm MUST huỷ mọi yêu cầu đang chờ.
- **FR-019**: Yêu cầu đang chờ MUST NOT tính vào sĩ số nhóm. Duyệt MUST bị từ chối khi nhóm đã đạt sĩ số tối đa, yêu cầu vẫn giữ nguyên.
- **FR-020**: Không đề xuất và không duyệt được tài khoản đã khoá hoặc không còn tồn tại. Từ chối các yêu cầu này vẫn làm được.
- **FR-021**: Thời điểm tham gia của người được duyệt MUST là lúc duyệt, để giới hạn lịch sử của 029 tính đúng.
- **FR-022**: Mọi thao tác duyệt/từ chối/xem danh sách MUST được kiểm quyền tại thời điểm thực hiện. Người vừa mất quyền quản trị bị từ chối kể cả khi màn hình của họ chưa kịp cập nhật.

**Giao diện**

- **FR-023**: Mục "Chế độ phê duyệt thành viên mới" trong Quản lý nhóm MUST thành công tắc hoạt động thật, bỏ nhãn "Sắp có". Mục "Cho phép dùng link tham gia nhóm" giữ nguyên "Sắp có".
- **FR-024**: Nút "Thêm thành viên" MUST hoạt động với mọi thành viên, không còn mờ hay báo "chỉ quản trị viên" với thành viên thường.

### Key Entities

- **Cấu hình nhóm** (mở rộng từ 029): thêm cờ "chế độ phê duyệt thành viên mới", mặc định bật.
- **Yêu cầu tham gia đang chờ**: gắn với một nhóm và một người được đề xuất (duy nhất theo cặp này), ghi người đề xuất và thời điểm đề xuất. Chỉ tồn tại trong lúc chờ. Được duyệt thì người đó thành thành viên, bị từ chối, bị chặn hoặc nhóm giải tán thì yêu cầu biến mất.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Khi chế độ phê duyệt bật, 0 người vào được nhóm qua đề xuất của thành viên thường mà không có một lần trưởng/phó nhóm bấm duyệt, kể cả từ phiên bản ứng dụng cũ.
- **SC-002**: Yêu cầu mới xuất hiện trên màn hình của trưởng/phó nhóm đang mở nhóm trong vòng 3 giây.
- **SC-003**: Sau khi duyệt, người được duyệt thấy nhóm trong danh sách hội thoại trong vòng 3 giây nếu đang mở ứng dụng.
- **SC-004**: Thành viên thường thêm được một người vào nhóm (thẳng hoặc thành yêu cầu chờ) trong không quá 3 thao tác từ màn thông tin nhóm.
- **SC-005**: Trong nhóm có nhiều quản trị viên, 100% yêu cầu chỉ có đúng một kết quả cuối (duyệt hoặc từ chối), không có trường hợp vừa được duyệt vừa bị từ chối.
- **SC-006**: Mọi nhóm đã tồn tại trước khi triển khai đều ở trạng thái bật phê duyệt ngay sau khi triển khai.

## Assumptions

- "Quản trị viên" trong spec này là trưởng nhóm và phó nhóm, cùng khái niệm với 029.
- Không có hạn dùng cho yêu cầu đang chờ: chúng nằm đó tới khi được xử lý. Nhóm tối đa vài trăm thành viên nên danh sách không phình tới mức cần tự dọn.
- Số người trong một lần đề xuất bị giới hạn giống giới hạn của một lần thêm thành viên hiện có. Không đặt trần riêng cho tổng số yêu cầu đang chờ: mỗi người chỉ có một yêu cầu (FR-016) và ai cũng chỉ đề xuất được người đã có tài khoản trong hệ thống nội bộ, nên không có đường spam từ bên ngoài.
- Người đề xuất sau đó được lên phó nhóm thì duyệt được cả yêu cầu do chính mình đề xuất. Vai trò tại lúc duyệt mới là thứ quyết định.
- Không có thao tác "duyệt tất cả / từ chối tất cả" ở đợt này. Duyệt từng người là đủ với quy mô nhóm hiện tại, thêm sau nếu cần.
- Người đề xuất không rút lại được yêu cầu, và không nhận thông báo khi yêu cầu bị từ chối (giống Zalo). Họ biết kết quả qua màn thêm thành viên (người đó không còn "Đang chờ duyệt") hoặc qua danh sách thành viên.
- Vai trò của người được duyệt luôn là thành viên thường.
- Tạo nhóm mới không đi qua phê duyệt: người tạo nhóm chọn thành viên ban đầu và trở thành trưởng nhóm.
- "Cho phép dùng link tham gia nhóm" là feature riêng về sau. Hàng chờ duyệt ở đây nên dùng lại được cho người vào bằng link.
- Tính năng dựa trên hạ tầng sẵn có: cấu hình nhóm và cổng kiểm quyền của 029, danh sách chặn của "Chặn khỏi nhóm", sự kiện realtime của nhóm, tin hệ thống lưu tham chiếu người dùng để hiện tên hiện tại.
