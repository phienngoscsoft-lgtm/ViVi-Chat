# Feature Specification: Trạng thái hoạt động đồng nhất trên mọi thiết bị

**Feature Branch**: `036-presence-status-sync`

**Created**: 2026-09-22

**Status**: Draft

**Input**: User description: "Trạng thái online hiện tại báo một kiểu trên điện thoại, một kiểu khác trên máy tính và trên web. Lúc đúng lúc sai, không ổn định. Mong muốn: làm giống Zalo — chấm xanh 'Đang hoạt động' khi người ta đang mở app, và dòng chữ 'Truy cập 5 phút trước' khi họ không còn mở. Quan trọng nhất là đúng và đồng nhất trên mọi thiết bị. Khi họ đã tắt app rồi thì độ chính xác không quan trọng."

## Bối cảnh vấn đề

Trạng thái hoạt động hiện được **mỗi máy tự suy ra** từ tín hiệu vào/ra kênh trò chuyện mà riêng máy đó nhận được. Vì mỗi máy nhận một tập tín hiệu khác nhau và ở thời điểm khác nhau, hai máy cùng nhìn một người có thể cho hai kết quả trái ngược. Sáu điểm gãy đã xác định:

1. Tín hiệu vào/ra phát theo **từng kết nối**, không theo người dùng → đóng một thiết bị là mọi người thấy người đó ngừng hoạt động, dù họ vẫn đang dùng thiết bị khác.
2. Trạng thái gắn với **từng cuộc trò chuyện**, không gắn với người dùng → phụ thuộc danh sách trò chuyện riêng của mỗi máy (bị giới hạn 100 mục).
3. Chỉ lấy ảnh chụp trạng thái **đúng một lần** lúc bắt đầu theo dõi, sau đó không bao giờ đối chiếu lại.
4. Khi đồng bộ lại chỉ ghi nhận "đang hoạt động", **không bao giờ ghi nhận "đã rời đi"** → người đã rời có thể kẹt ở trạng thái đang hoạt động vô thời hạn.
5. Ngừng theo dõi một cuộc trò chuyện không dọn trạng thái cũ → tồn dư dữ liệu sai.
6. Ứng dụng di động xuống nền làm mất kết nối → bị coi là đã rời đi ngay lập tức, không có khoảng ân hạn.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Nhìn đâu cũng thấy giống nhau (Priority: P1)

An đang mở ứng dụng trên điện thoại. Bình mở danh sách trò chuyện trên máy tính, đồng thời mở bản web ở máy khác và mở ứng dụng trên điện thoại của mình. Cả ba nơi đều phải hiển thị An là **đang hoạt động** — không nơi nào nói khác.

**Why this priority**: Đây chính là điều người dùng phàn nàn. Không có nó thì mọi phần còn lại vô nghĩa, vì người dùng sẽ tiếp tục không tin vào chỉ báo trạng thái.

**Independent Test**: Mở cùng một tài khoản ở ba nền tảng, để một người thứ hai mở ứng dụng, kiểm tra cả ba nơi cùng hiện đang hoạt động trong vòng một chu kỳ làm mới.

**Acceptance Scenarios**:

1. **Given** An đang mở ứng dụng, **When** Bình xem An trên điện thoại, máy tính và web cùng lúc, **Then** cả ba nơi đều hiển thị An đang hoạt động.
2. **Given** An đang mở ứng dụng trên hai thiết bị cùng lúc, **When** An đóng một trong hai thiết bị, **Then** Bình vẫn thấy An đang hoạt động ở mọi nơi.
3. **Given** An vừa mở ứng dụng lên, **When** Bình đang xem danh sách trò chuyện, **Then** An chuyển sang đang hoạt động trong vòng tối đa một chu kỳ làm mới mà Bình không phải thao tác gì.

---

### User Story 2 - Biết người ta rời đi bao lâu rồi (Priority: P2)

Bình mở cuộc trò chuyện với An. An không còn mở ứng dụng. Thay vì chỉ thấy "Không hoạt động" vô nghĩa, Bình thấy **"Truy cập 5 phút trước"** — đủ để biết có nên chờ trả lời ngay hay không.

**Why this priority**: Đây là giá trị mà người dùng nêu đích danh khi đối chiếu với Zalo. Nhưng nó chỉ có ý nghĩa khi Story 1 đã đúng — một mốc thời gian dựng trên dữ liệu sai còn tệ hơn không có.

**Independent Test**: Để một tài khoản đóng ứng dụng, chờ vài phút, kiểm tra dòng chữ hiển thị đúng khoảng thời gian đã trôi qua và giống nhau trên mọi thiết bị đang xem.

**Acceptance Scenarios**:

1. **Given** An đã rời đi 5 phút, **When** Bình xem An, **Then** hiển thị "Truy cập 5 phút trước".
2. **Given** An đã rời đi 3 giờ, **When** Bình xem An, **Then** hiển thị theo đơn vị giờ.
3. **Given** An đã rời đi 2 ngày, **When** Bình xem An, **Then** hiển thị theo đơn vị ngày.
4. **Given** hệ thống chưa từng ghi nhận An hoạt động, **When** Bình xem An, **Then** hiển thị trạng thái không hoạt động chung chung, không hiện mốc thời gian bịa.

---

### User Story 3 - Bấm home rồi quay lại không bị coi là đã rời đi (Priority: P2)

An đang nhắn tin thì bấm home để tra cứu gì đó, 30 giây sau quay lại. Trong 30 giây đó An vẫn phải được coi là **đang hoạt động**, không nhấp nháy sang trạng thái đã rời rồi quay lại.

**Why this priority**: Không có khoảng ân hạn thì chỉ báo sẽ nhấp nháy liên tục trong lúc dùng bình thường, làm hỏng cảm giác tin cậy vừa xây được ở Story 1.

**Independent Test**: Bấm home rồi quay lại sau 30 giây, quan sát máy thứ hai không thấy trạng thái đổi.

**Acceptance Scenarios**:

1. **Given** An đang hoạt động, **When** An bấm home và quay lại sau 30 giây, **Then** Bình không thấy trạng thái của An thay đổi.
2. **Given** An bấm home và không quay lại, **When** quá khoảng ân hạn, **Then** An chuyển sang hiển thị mốc thời gian truy cập.
3. **Given** An quay lại ứng dụng sau một thời gian dài, **When** ứng dụng trở lại tiền cảnh, **Then** trạng thái của những người An đang xem được làm mới ngay, không chờ hết chu kỳ.

---

### User Story 4 - Không dò được trạng thái người lạ (Priority: P3)

Một tài khoản bất kỳ không thể dùng ứng dụng để biết một người hoàn toàn xa lạ có đang online hay không. Chỉ những người có quan hệ trò chuyện mới thấy trạng thái của nhau.

**Why this priority**: Là yêu cầu riêng tư tối thiểu, không phải giá trị người dùng nhìn thấy, nhưng phải có từ đầu vì vá sau sẽ phải đổi giao kèo dữ liệu.

**Independent Test**: Hỏi trạng thái của một tài khoản không có quan hệ trò chuyện nào, kiểm tra hệ thống không tiết lộ.

**Acceptance Scenarios**:

1. **Given** An và Cường chưa từng trò chuyện và không chung nhóm nào, **When** An hỏi trạng thái của Cường, **Then** hệ thống không tiết lộ trạng thái thật của Cường.
2. **Given** An và Bình có cuộc trò chuyện riêng, **When** An hỏi trạng thái của Bình, **Then** hệ thống trả về trạng thái thật.
3. **Given** An và Dũng cùng trong một nhóm, **When** An xem danh sách thành viên nhóm, **Then** An thấy trạng thái của Dũng.

---

### Edge Cases

- **Máy chủ thời gian thực ngừng phản hồi**: hệ thống không được báo toàn bộ người dùng là đã rời đi chỉ vì mất nguồn dữ liệu. Giữ trạng thái gần nhất đã biết và không dựng mốc thời gian sai.
- **Kho lưu trạng thái bị xoá hoặc khởi động lại**: mọi người tạm thời mất mốc truy cập. Hiển thị trạng thái không hoạt động chung chung, và tự bồi lại trong vòng một chu kỳ cho người đang online.
- **Đồng hồ thiết bị lệch so với máy chủ**: dòng "Truy cập X phút trước" không được hiện số âm hay giá trị vô lý; luôn kẹp về mốc gần nhất hợp lệ.
- **Người dùng mở ứng dụng ở rất nhiều thiết bị**: chỉ cần một thiết bị còn mở là đang hoạt động.
- **Đổi tài khoản trên cùng một máy**: trạng thái của tài khoản cũ phải bị xoá sạch, không rò sang tài khoản mới.
- **Danh sách người cần xem trạng thái rất dài** (nhóm đông, danh sách trò chuyện dài): không được biến thành nhiều yêu cầu riêng lẻ theo số người hiển thị.
- **Mất mạng ở phía người xem**: giữ nguyên trạng thái hiển thị gần nhất, không nhảy loạn; làm mới ngay khi có mạng lại.
- **Người dùng bị khoá tài khoản khi đang online**: không tiếp tục hiển thị đang hoạt động sau khi bị đá khỏi hệ thống.

## Requirements *(mandatory)*

### Functional Requirements

**Nguồn chân lý và tính đồng nhất**

- **FR-001**: Hệ thống MUST xác định trạng thái hoạt động ở phía máy chủ; ứng dụng khách KHÔNG được tự suy ra trạng thái từ tín hiệu cục bộ của riêng nó.
- **FR-002**: Mọi thiết bị hỏi về cùng một người tại cùng một thời điểm MUST nhận cùng một câu trả lời.
- **FR-003**: Trạng thái MUST gắn với **người dùng**, không gắn với từng cuộc trò chuyện; một người đang mở ứng dụng phải được coi là đang hoạt động ở mọi nơi họ xuất hiện (danh sách trò chuyện, khung chat, danh sách thành viên nhóm, bảng thông tin).
- **FR-004**: Một người dùng mở ứng dụng ở nhiều thiết bị MUST được coi là đang hoạt động chừng nào còn ít nhất một thiết bị đang mở.
- **FR-005**: Hệ thống MUST tự sửa sai theo chu kỳ — một lần bỏ lỡ tín hiệu KHÔNG được để lại trạng thái sai vĩnh viễn.

**Mốc thời gian truy cập**

- **FR-006**: Hệ thống MUST ghi nhận mốc "lần cuối còn hoạt động" cho mỗi người dùng đang mở ứng dụng.
- **FR-007**: Hệ thống MUST coi một người là **đang hoạt động** khi mốc lần cuối còn hoạt động nằm trong khoảng ân hạn 60 giây.
- **FR-008**: Ngoài khoảng ân hạn, hệ thống MUST hiển thị khoảng thời gian đã trôi qua theo đơn vị phù hợp: phút, giờ, rồi ngày.
- **FR-009**: Khi không có mốc nào được ghi nhận, hệ thống MUST hiển thị trạng thái không hoạt động chung chung, KHÔNG được bịa mốc thời gian.
- **FR-010**: Mốc thời gian MUST được diễn giải theo giờ máy chủ, không theo đồng hồ thiết bị, và không bao giờ hiển thị khoảng âm.

**Hành vi phía ứng dụng khách**

- **FR-011**: Ứng dụng khách MUST gom mọi yêu cầu trạng thái vào **một nguồn phát duy nhất**, hỏi theo lô cho các người dùng đang hiển thị. Mỗi thành phần giao diện KHÔNG được tự hỏi riêng.
- **FR-012**: Ứng dụng khách MUST làm mới trạng thái theo chu kỳ khoảng 20 giây khi đang ở tiền cảnh.
- **FR-013**: Ứng dụng khách MUST làm mới ngay khi mở màn hình có hiển thị trạng thái và khi ứng dụng quay lại tiền cảnh.
- **FR-014**: Ứng dụng khách MUST NGỪNG dùng tín hiệu rời kênh để kết luận một người đã rời đi.
- **FR-015**: Ứng dụng khách MAY dùng tín hiệu vào kênh để bật trạng thái đang hoạt động tức thì, nhưng kết quả cuối cùng MUST do máy chủ quyết định.
- **FR-016**: Ứng dụng khách MUST dừng hỏi trạng thái khi xuống nền, và MUST xoá sạch trạng thái đã lưu khi đổi tài khoản hoặc đăng xuất.
- **FR-017**: Khi không lấy được trạng thái (mất mạng, máy chủ lỗi), ứng dụng khách MUST giữ nguyên hiển thị gần nhất thay vì chuyển tất cả sang không hoạt động.

**Hiển thị**

- **FR-018**: Chấm xanh đang hoạt động MUST hiển thị nhất quán ở mọi nơi có avatar người dùng.
- **FR-019**: Dòng chữ trạng thái MUST có bản tiếng Việt và tiếng Anh.
- **FR-020**: Nhóm trò chuyện KHÔNG hiển thị trạng thái hoạt động (giữ nguyên hành vi hiện tại là hiện số thành viên).

**Riêng tư**

- **FR-021**: Hệ thống MUST chỉ tiết lộ trạng thái của những người mà người hỏi có quan hệ trò chuyện (trò chuyện riêng đã có, hoặc cùng một nhóm).
- **FR-022**: Với người dùng không có quan hệ trò chuyện, hệ thống MUST trả lời như thể không có dữ liệu, không phân biệt được với người thật sự chưa từng hoạt động.

**Hiệu năng và độ bền**

- **FR-023**: Việc thu thập trạng thái toàn hệ thống MUST thực hiện bằng một thao tác duy nhất theo chu kỳ, KHÔNG hỏi lần lượt từng người.
- **FR-024**: Đường đọc và đường ghi trạng thái MUST KHÔNG chặn luồng xử lý đẩy thông báo hiện có.
- **FR-025**: Việc lưu trạng thái MUST KHÔNG ghi vào cơ sở dữ liệu quan hệ chính.
- **FR-026**: Khi nguồn dữ liệu thời gian thực không phản hồi, hệ thống MUST giữ nguyên dữ liệu đã có thay vì xoá trắng hay đánh dấu toàn bộ là đã rời đi.

### Key Entities

- **Trạng thái hoạt động của người dùng**: gắn với một người dùng; gồm mốc thời gian lần cuối còn hoạt động và trạng thái suy ra (đang hoạt động / đã rời đi kèm khoảng thời gian). Là dữ liệu tạm, sống được mà không cần bền vững tuyệt đối.
- **Ảnh chụp người đang online**: tập hợp người dùng đang mở ứng dụng tại một thời điểm, lấy theo chu kỳ từ hệ thống thời gian thực.
- **Yêu cầu trạng thái theo lô**: danh sách người dùng mà một màn hình đang cần biết trạng thái, gửi đi trong một lần hỏi.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Với một người đang mở ứng dụng, **100%** các thiết bị đang xem hiển thị cùng một trạng thái sau tối đa một chu kỳ làm mới (≤ 20 giây).
- **SC-002**: Người dùng mở ứng dụng lên được thể hiện là đang hoạt động trên máy của người khác trong vòng **20 giây**.
- **SC-003**: Người dùng đang mở ứng dụng ở nhiều thiết bị và đóng bớt một thiết bị **không bao giờ** bị hiển thị là đã rời đi.
- **SC-004**: Người dùng rời ứng dụng dưới 60 giây rồi quay lại **không** gây ra thay đổi trạng thái nhìn thấy được ở phía người xem.
- **SC-005**: Dòng "Truy cập X phút trước" sai lệch không quá **1 phút** so với thời điểm rời đi thật.
- **SC-006**: Một màn hình hiển thị 50 người dùng chỉ phát sinh **1** yêu cầu trạng thái mỗi chu kỳ, không phải 50.
- **SC-007**: Thu thập trạng thái toàn hệ thống tốn **1** thao tác mỗi chu kỳ bất kể có bao nhiêu người đang online.
- **SC-008**: Tính năng KHÔNG làm tăng độ trễ của việc gửi/nhận tin nhắn và đẩy thông báo so với trước khi có nó.
- **SC-009**: Khi hệ thống thời gian thực ngừng phản hồi, **0** người dùng bị hiển thị sai thành đã rời đi trong vòng 2 phút đầu.
- **SC-010**: Trạng thái của người không có quan hệ trò chuyện **không bao giờ** bị tiết lộ.

## Assumptions

- Mỗi ứng dụng khách đã duy trì một kênh riêng theo người dùng ngay khi kết nối; sự hiện diện trên kênh đó là chỉ báo tin cậy cho "đang mở ứng dụng", độc lập với danh sách trò chuyện.
- Hạ tầng thời gian thực và kho lưu trữ tạm đã có sẵn trong hệ thống; tính năng này KHÔNG cần thêm thành phần hạ tầng mới và KHÔNG cần đổi cấu hình máy chủ thời gian thực.
- Chu kỳ làm mới 20 giây và khoảng ân hạn 60 giây là giá trị khởi đầu, chỉnh được qua cấu hình mà không phải sửa mã.
- Độ chính xác sau khi người dùng đã đóng hẳn ứng dụng KHÔNG quan trọng — người dùng đã nói rõ điều này. Trạng thái có thể còn hiển thị đang hoạt động thêm tối đa một khoảng ân hạn.
- Không yêu cầu người dùng được phép tắt hiển thị trạng thái của mình (tuỳ chọn riêng tư kiểu Viber/WhatsApp) trong phạm vi này.
- Mốc truy cập KHÔNG cần sống qua lần khởi động lại của kho lưu tạm; mất mốc chỉ làm hiển thị lùi về trạng thái chung chung, không gây lỗi.
- Không hiển thị trạng thái hoạt động cho nhóm; giữ nguyên hiện số thành viên như hiện tại.
- Phạm vi giới hạn ở máy chủ và ứng dụng khách; KHÔNG đổi cấu hình máy chủ thời gian thực và KHÔNG thay đổi lược đồ cơ sở dữ liệu quan hệ.
