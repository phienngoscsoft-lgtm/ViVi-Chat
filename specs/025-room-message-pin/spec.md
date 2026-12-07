# Feature Specification: Ghim tin nhắn trong nhóm

**Feature Branch**: `025-room-message-pin`

**Created**: 2026-07-29

**Status**: Draft

**Input**: User description: "Ghim tin nhắn trong nhóm (room chat). Hiện pin tin nhắn chỉ hoạt động cho DM: backend từ chối ghim với hội thoại kiểu nhóm, không có endpoint lấy danh sách ghim cho nhóm, màn hình chat bỏ qua pin ở nhánh nhóm, nhưng context menu vẫn hiện nút 'Ghim tin nhắn' trong nhóm nên bấm vào báo lỗi. Cần: mở ghim cho hội thoại nhóm, danh sách tin ghim của nhóm, đồng bộ realtime + dấu vết trong lịch sử, banner tin ghim + nhảy tới tin ghim, nạp danh sách ghim khi mở nhóm. Quyền: MỌI thành viên nhóm đều được ghim/bỏ ghim, ghim là chung cho cả nhóm. Giữ nguyên hành vi DM hiện có, không hồi quy. Chỉ tái sử dụng hạ tầng sẵn có."

## Bối cảnh — vì sao có feature này

Ghim tin nhắn đã hoạt động đầy đủ trong hội thoại 1-1 (feature 003): người dùng ghim một tin, banner ghim hiện ở đầu khung chat, cả hai phía thấy ngay lập tức, và lịch sử chat có dấu vết "X đã ghim một tin nhắn".

Trong **nhóm**, tính năng này chưa được triển khai — nhưng UI vẫn hiển thị mục "Ghim tin nhắn" trong menu ngữ cảnh của tin nhắn. Người dùng bấm vào và nhận thông báo lỗi. Đây vừa là tính năng thiếu, vừa là lỗi UX đang tồn tại trên bản đang chạy.

Nhóm là nơi ghim tin **có giá trị cao hơn cả DM**: link họp, quy định nhóm, chốt lịch, file quan trọng dễ bị trôi khi nhiều người cùng nhắn.

## Clarifications

### Session 2026-07-29

- Q: Tin đang được nhóm ghim nhưng thành viên đó đã xoá lịch sử / ẩn tin phía mình — banner ghim của họ hiển thị thế nào? → A: Vẫn hiện cho mọi thành viên, giống hành vi hội thoại 1-1 hiện tại. Ghim là trạng thái chung của nhóm; danh sách ghim không lọc theo mốc ẩn riêng của từng người.
- Q: Giới hạn số tin ghim trong nhóm nên đặt thế nào? → A: Không giới hạn số tin được ghim, nhưng danh sách trả về khi mở nhóm chỉ lấy 50 tin ghim mới nhất.
- Q: Có cần chống spam ghim/bỏ ghim trong nhóm không? → A: Có — giới hạn 30 thao tác ghim/bỏ ghim mỗi phút cho mỗi người, dùng hạ tầng giới hạn tần suất sẵn có.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Ghim tin quan trọng để cả nhóm luôn nhìn thấy (Priority: P1)

Một thành viên trong nhóm gửi thông tin quan trọng (địa điểm họp, quy định nhóm, link tài liệu). Bất kỳ thành viên nào cũng có thể ghim tin đó lên đầu khung chat, để mọi người mở nhóm ra là thấy ngay mà không phải cuộn ngược tìm lại. Khi thông tin hết giá trị, bất kỳ thành viên nào cũng gỡ ghim được.

**Why this priority**: Đây là toàn bộ giá trị cốt lõi của feature và cũng là thứ vá lỗi "bấm ghim thì báo lỗi" đang tồn tại. Chỉ cần US1 là đã có MVP dùng được thật.

**Independent Test**: Mở một nhóm, giữ/chuột phải một tin nhắn → chọn "Ghim tin nhắn" → banner ghim hiện ở đầu khung chat với nội dung tin đó. Chọn "Bỏ ghim" → banner biến mất. Không cần thiết bị thứ hai để kiểm.

**Acceptance Scenarios**:

1. **Given** người dùng đang ở trong một nhóm mình là thành viên, **When** họ mở menu của một tin nhắn và chọn "Ghim tin nhắn", **Then** thao tác thành công (không báo lỗi) và banner ghim hiện ở đầu khung chat với nội dung tin vừa ghim.
2. **Given** một tin đang được ghim trong nhóm, **When** người dùng chọn "Bỏ ghim" (từ menu tin nhắn hoặc từ chính banner), **Then** tin đó biến mất khỏi banner ghim.
3. **Given** một tin đang được ghim, **When** người dùng mở menu của chính tin đó, **Then** nhãn hiển thị là "Bỏ ghim" thay vì "Ghim tin nhắn".
4. **Given** một thành viên A đã ghim một tin, **When** thành viên B (không phải người ghim, không phải chủ nhóm) chọn bỏ ghim tin đó, **Then** thao tác thành công — ghim là tài sản chung của nhóm.
5. **Given** người dùng KHÔNG phải thành viên của nhóm, **When** họ cố ghim một tin trong nhóm đó, **Then** hệ thống từ chối thao tác.
6. **Given** nhiều tin đang được ghim trong nhóm, **When** người dùng xem banner, **Then** banner hiển thị tin ghim mới nhất kèm chỉ báo số tin ghim còn lại, và mở rộng được để xem toàn bộ danh sách theo thứ tự ghim mới → cũ.

---

### User Story 2 - Mọi thành viên thấy thay đổi ghim ngay lập tức (Priority: P2)

Khi một thành viên ghim hoặc bỏ ghim, tất cả thành viên khác đang mở nhóm thấy banner cập nhật ngay mà không phải tải lại. Đồng thời một dòng dấu vết xuất hiện trong dòng thời gian chat ("… đã ghim một tin nhắn") để cả nhóm biết ai vừa thay đổi gì — quan trọng trong nhóm đông người, tránh tình trạng tin bị gỡ ghim mà không ai biết vì sao.

**Why this priority**: Không có phần này, ghim vẫn dùng được nhưng người khác phải thoát vào lại mới thấy — trải nghiệm lệch hẳn so với DM đã có.

**Independent Test**: Mở cùng một nhóm trên hai thiết bị/hai tài khoản. Ghim ở máy A → máy B thấy banner cập nhật và thấy dòng dấu vết trong khung chat, không cần thao tác gì.

**Acceptance Scenarios**:

1. **Given** hai thành viên cùng đang mở một nhóm, **When** thành viên A ghim một tin, **Then** banner ghim trên màn hình thành viên B cập nhật mà B không cần tải lại.
2. **Given** hai thành viên cùng đang mở một nhóm, **When** thành viên A bỏ ghim một tin, **Then** tin đó biến mất khỏi banner trên màn hình B.
3. **Given** thành viên A vừa ghim một tin, **When** các thành viên khác nhìn vào dòng thời gian chat, **Then** họ thấy một dòng dấu vết ghi nhận A đã ghim tin đó, đặt đúng vị trí thời gian.
4. **Given** cùng một sự kiện ghim đến hai lần (mạng chập chờn, kết nối lại), **When** giao diện xử lý, **Then** dòng dấu vết chỉ xuất hiện một lần — không bị trùng lặp.
5. **Given** một tin đã được ghim sẵn, **When** một thành viên khác ghim lại đúng tin đó, **Then** không có ghim trùng và không sinh thêm dòng dấu vết mới.

---

### User Story 3 - Mở lại nhóm vẫn thấy đầy đủ tin đã ghim (Priority: P3)

Người dùng thoát app, quay lại nhóm sau nhiều ngày. Banner ghim hiện đầy đủ các tin đang ghim, kể cả những tin đã trôi rất xa khỏi màn hình. Bấm vào một tin trong banner sẽ nhảy tới đúng vị trí tin đó trong khung chat.

**Why this priority**: Đây là phần khiến ghim thực sự hữu ích lâu dài. Nếu thiếu, ghim chỉ tồn tại trong phiên đang mở.

**Independent Test**: Ghim một tin cũ, thoát hẳn app, mở lại nhóm → banner vẫn hiện tin đó. Bấm vào banner → khung chat nhảy tới đúng tin.

**Acceptance Scenarios**:

1. **Given** một nhóm có các tin đang ghim, **When** người dùng mở nhóm đó, **Then** banner ghim hiện đầy đủ danh sách tin đang ghim ngay khi màn hình tải xong.
2. **Given** một tin đang ghim nằm ngoài trang tin nhắn gần nhất được tải, **When** người dùng bấm vào tin đó trong banner, **Then** khung chat nhảy tới và làm nổi bật đúng tin đó.
3. **Given** người dùng mất mạng rồi kết nối lại khi đang mở nhóm, **When** kết nối phục hồi, **Then** banner ghim đồng bộ lại đúng trạng thái hiện tại trên máy chủ.
4. **Given** một tin đính kèm (ảnh/file/sticker) được ghim, **When** người dùng xem banner, **Then** banner hiển thị mô tả nhận biết được cho tin đó thay vì để trống.

---

### Edge Cases

- **Người ghim đã rời nhóm hoặc bị mời ra**: Tin vẫn giữ nguyên trạng thái ghim; banner và dòng dấu vết vẫn hiển thị tên người đã ghim. Thành viên còn lại vẫn gỡ ghim được.
- **Tin bị xoá cứng khỏi hệ thống**: Mục ghim trỏ tới tin không còn tồn tại được bỏ qua khi hiển thị, không làm hỏng banner.
- **Ghim/bỏ ghim khi mạng yếu**: Giao diện phản hồi ngay (lạc quan); nếu máy chủ báo lỗi thì hoàn tác trạng thái và hiện thông báo lỗi cho người dùng.
- **Hai thành viên ghim/bỏ ghim cùng một tin gần như đồng thời**: Kết quả cuối cùng phải nhất quán trên mọi máy — không có máy nào kẹt ở trạng thái sai.
- **Nhóm có rất nhiều tin ghim**: Banner ở dạng thu gọn vẫn chỉ chiếm một dòng; danh sách đầy đủ chỉ hiện khi người dùng mở rộng. Khi vượt 50 tin ghim, chỉ 50 tin ghim mới nhất được hiển thị — các tin cũ hơn vẫn giữ trạng thái ghim trong hệ thống và sẽ xuất hiện trở lại khi những tin mới hơn được bỏ ghim.
- **Ghim tin trong nhóm mà người dùng vừa được thêm vào**: Thành viên mới thấy toàn bộ tin đang ghim của nhóm, kể cả những tin được ghim trước khi họ vào.
- **Thành viên đã xoá lịch sử trò chuyện hoặc ẩn riêng chính tin đang được ghim**: Banner ghim vẫn hiển thị tin đó cho họ (ghim là trạng thái chung của nhóm). Vì tin không có trong khung chat của riêng họ, thao tác nhảy tới tin sẽ không tìm thấy vị trí — hệ thống chỉ hiện một thông báo nhẹ thay vì báo lỗi hay treo màn hình.
- **Hội thoại 1-1 sau khi thay đổi**: Mọi hành vi ghim của DM giữ nguyên như trước, không được hồi quy.

## Requirements *(mandatory)*

### Functional Requirements

**Ghim và bỏ ghim trong nhóm**

- **FR-001**: Hệ thống PHẢI cho phép ghim và bỏ ghim tin nhắn trong hội thoại kiểu nhóm, không chỉ hội thoại 1-1.
- **FR-002**: Mọi thành viên của nhóm PHẢI được phép ghim và bỏ ghim, không phân biệt vai trò (chủ nhóm, quản trị viên, thành viên) và không phân biệt ai là người ghim trước đó.
- **FR-003**: Ghim PHẢI là trạng thái chung của nhóm — một tin được ghim thì mọi thành viên đều thấy nó trong banner ghim; không có ghim riêng theo từng người.
- **FR-004**: Hệ thống PHẢI từ chối thao tác ghim/bỏ ghim từ người không phải thành viên của nhóm.
- **FR-005**: Thao tác ghim PHẢI mang tính lặp-lại-an-toàn: ghim một tin đã ghim không tạo bản ghi trùng và không sinh dấu vết mới; bỏ ghim một tin chưa ghim không gây lỗi.
- **FR-006**: Một tin nhắn tại một thời điểm chỉ có tối đa một trạng thái ghim.
- **FR-006a**: Hệ thống PHẢI giới hạn tần suất thao tác ghim/bỏ ghim ở mức **30 lần mỗi phút cho mỗi người dùng**, và trả lỗi rõ ràng khi vượt ngưỡng — tránh việc một thành viên làm ngập dòng thời gian và luồng realtime của cả nhóm.

**Danh sách tin ghim của nhóm**

- **FR-007**: Hệ thống PHẢI cung cấp cách lấy danh sách các tin đang ghim của một nhóm, kèm đủ nội dung để hiển thị (nội dung/mô tả tin, người gửi, thời điểm, người ghim, thời điểm ghim).
- **FR-008**: Danh sách tin ghim PHẢI được sắp xếp theo thời điểm ghim, mới nhất trước.
- **FR-008a**: Số tin nhắn được ghim trong một nhóm KHÔNG bị giới hạn, nhưng danh sách trả về khi mở nhóm PHẢI giới hạn ở **50 tin ghim mới nhất** để bảo vệ thời gian mở nhóm.
- **FR-009**: Hệ thống PHẢI từ chối trả danh sách tin ghim cho người không phải thành viên nhóm.
- **FR-010**: Mục ghim trỏ tới tin đã bị xoá khỏi hệ thống PHẢI được loại khỏi danh sách trả về thay vì gây lỗi.
- **FR-010a**: Danh sách tin ghim của nhóm PHẢI giống nhau với mọi thành viên — KHÔNG lọc theo việc từng người đã xoá lịch sử trò chuyện hay ẩn riêng tin đó, nhất quán với hành vi hiện có của hội thoại 1-1.
- **FR-010b**: Khi người dùng bấm vào một tin ghim mà tin đó không có trong khung chat của họ (do đã ẩn/xoá lịch sử phía mình), hệ thống PHẢI hiện thông báo nhẹ cho biết không tới được tin đó, thay vì báo lỗi hoặc để giao diện không phản hồi.

**Đồng bộ realtime và dấu vết lịch sử**

- **FR-011**: Khi một thành viên ghim hoặc bỏ ghim, hệ thống PHẢI phát thông báo thay đổi tới mọi thành viên đang mở nhóm đó.
- **FR-012**: Thông báo thay đổi ghim PHẢI đủ thông tin để giao diện vừa cập nhật banner, vừa chèn một dòng dấu vết vào dòng thời gian chat (ai thao tác, ghim hay bỏ ghim, tin nào, nội dung tóm tắt, thời điểm).
- **FR-013**: Mỗi lần ghim/bỏ ghim PHẢI được ghi lại làm một mục lịch sử để người mở nhóm sau vẫn thấy dấu vết, không chỉ người đang online lúc đó.
- **FR-014**: Khi tải lịch sử tin nhắn của nhóm, hệ thống PHẢI trả kèm các mục dấu vết ghim thuộc cùng khoảng thời gian để giao diện dựng đúng dòng thời gian.
- **FR-015**: Giao diện PHẢI khử trùng lặp dấu vết ghim theo định danh sự kiện — cùng một sự kiện nhận nhiều lần chỉ hiển thị một dòng.
- **FR-016**: Thay đổi ghim KHÔNG được gửi thông báo đẩy (push) tới thành viên — nhất quán với hành vi hiện có của hội thoại 1-1.

**Giao diện trong nhóm**

- **FR-017**: Màn hình chat nhóm PHẢI hiển thị banner tin ghim ở đầu khung chat khi nhóm có ít nhất một tin đang ghim, với cùng cách trình bày như hội thoại 1-1 (thu gọn một dòng + mở rộng xem toàn bộ).
- **FR-018**: Khi mở một nhóm, giao diện PHẢI nạp danh sách tin ghim cùng lúc với lịch sử tin nhắn.
- **FR-019**: Tin đang ghim nằm ngoài trang lịch sử vừa tải PHẢI được đưa vào dữ liệu màn hình để banner hiển thị đúng và thao tác nhảy tới tin hoạt động được.
- **FR-020**: Bấm vào một mục trong banner ghim PHẢI đưa khung chat tới đúng tin đó và làm nổi bật nó — trừ trường hợp tin đã bị ẩn khỏi lịch sử riêng của người dùng, khi đó áp dụng FR-010b.
- **FR-021**: Menu ngữ cảnh của tin nhắn trong nhóm PHẢI hiển thị đúng nhãn theo trạng thái: "Ghim tin nhắn" khi chưa ghim, "Bỏ ghim" khi đang ghim.
- **FR-022**: Khi thao tác ghim/bỏ ghim thất bại, giao diện PHẢI hoàn tác trạng thái hiển thị và thông báo lỗi cho người dùng.
- **FR-023**: Sau khi kết nối realtime phục hồi, giao diện PHẢI đồng bộ lại danh sách ghim của nhóm với máy chủ.

**Không hồi quy**

- **FR-024**: Toàn bộ hành vi ghim hiện có của hội thoại 1-1 PHẢI giữ nguyên: cách hiển thị banner, dấu vết lịch sử, đồng bộ realtime, và việc tự bỏ ghim khi tin bị thu hồi.

### Key Entities

- **Tin ghim (đã có)**: đánh dấu một tin nhắn đang được ghim trong một hội thoại. Thuộc tính: tin nào, thuộc hội thoại nào, ai ghim, ghim lúc nào. Hiện chỉ được tạo cho hội thoại 1-1; feature này mở rộng sang hội thoại nhóm mà **không đổi cấu trúc dữ liệu**.
- **Dấu vết ghim (đã có)**: một mục lịch sử ghi lại hành động ghim/bỏ ghim. Thuộc tính: định danh sự kiện, hội thoại, tin nhắn, người thao tác, loại hành động, nội dung tóm tắt tại thời điểm đó, thời điểm.
- **Hội thoại (đã có)**: có phân biệt kiểu 1-1 và kiểu nhóm. Đây là chỗ hiện đang chặn ghim với kiểu nhóm.
- **Thành viên hội thoại (đã có)**: dùng để xác định quyền ghim — chỉ thành viên mới được thao tác.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Trong nhóm, thao tác ghim một tin nhắn thành công ở **100%** số lần thử với thành viên hợp lệ — không còn trường hợp bấm ghim và nhận thông báo lỗi.
- **SC-002**: Sau khi một thành viên ghim, các thành viên khác đang mở nhóm thấy banner cập nhật trong vòng **dưới 2 giây** ở điều kiện mạng bình thường.
- **SC-003**: Người dùng mở một nhóm có tin ghim thấy banner ghim hiển thị đầy đủ trong vòng **dưới 2 giây** kể từ khi màn hình chat tải xong.
- **SC-004**: Bấm vào một tin trong banner ghim đưa người dùng tới đúng tin đó ở **100%** trường hợp tin còn nằm trong lịch sử của người dùng, kể cả khi tin nằm ngoài 50 tin gần nhất. Với tin đã bị ẩn khỏi lịch sử riêng của họ, hệ thống hiện thông báo nhẹ thay vì im lặng hoặc báo lỗi.
- **SC-005**: Người không phải thành viên bị từ chối ở **100%** thao tác ghim, bỏ ghim và xem danh sách ghim của nhóm (kiểm bằng test tích hợp).
- **SC-006**: Ghim lặp lại cùng một tin **không** làm tăng số tin ghim của nhóm và **không** sinh thêm dòng dấu vết (kiểm bằng test tích hợp).
- **SC-007**: Toàn bộ test hiện có của tính năng ghim trong hội thoại 1-1 vẫn xanh sau thay đổi — **không có hồi quy**.
- **SC-008**: Một sự kiện ghim nhận trùng nhiều lần chỉ tạo **đúng một** dòng dấu vết trong khung chat.
- **SC-009**: Người dùng thực hiện quá **30 thao tác ghim/bỏ ghim trong một phút** bị hệ thống từ chối các thao tác vượt ngưỡng kèm thông báo rõ ràng (kiểm bằng test tích hợp).
- **SC-010**: Nhóm có trên 50 tin đang ghim vẫn mở được banner trong **dưới 2 giây**, hiển thị đúng 50 tin ghim mới nhất.

## Assumptions

- **Không giới hạn số tin được ghim** trong một nhóm — giống hành vi hiện tại của hội thoại 1-1; chỉ giới hạn số tin ghim **trả về khi mở nhóm** (FR-008a). Banner ở dạng thu gọn đã đủ giữ giao diện gọn khi có nhiều tin ghim, nên chưa cần chặn thao tác ghim.
- **Không cần thông báo đẩy** khi có thay đổi ghim, thống nhất với hành vi hiện có của hội thoại 1-1 (FR-016).
- **Không cần thay đổi cấu trúc dữ liệu**: các bảng lưu tin ghim và dấu vết ghim đã gắn với hội thoại nói chung (không riêng 1-1), nên chỉ cần gỡ chặn ở tầng nghiệp vụ và bổ sung đường đọc dữ liệu cho nhóm.
- **Nhắn tin nhóm, thành viên nhóm và kênh realtime của nhóm đã hoạt động** (feature 014) và được tái sử dụng nguyên trạng.
- **Người dùng đang mở nhóm** mới nhận cập nhật realtime; người chưa mở sẽ thấy trạng thái đúng khi mở nhóm.

## Out of Scope

- **Thu hồi tin nhắn trong nhóm** — hiện tính năng thu hồi cũng chỉ hỗ trợ hội thoại 1-1. Vì trong nhóm chưa thu hồi được nên feature này không xử lý việc tự bỏ ghim khi tin bị thu hồi trong nhóm. Khi nào mở thu hồi cho nhóm thì xử lý cùng lúc ở feature đó.
- **Phân quyền ghim theo vai trò** (chỉ chủ nhóm/quản trị viên được ghim) — đã chốt là mọi thành viên đều được ghim.
- **Chặn ghim khi nhóm đã có quá nhiều tin ghim** và cơ chế tự gỡ ghim cũ nhất khi vượt hạn mức — feature này không chặn thao tác ghim, chỉ giới hạn số tin ghim trả về khi mở nhóm (FR-008a).
- **Phân trang / tải thêm tin ghim** ngoài 50 tin ghim mới nhất.
- **Thông báo đẩy khi có tin được ghim**.
- **Ghim hội thoại** (đưa nhóm lên đầu danh sách trò chuyện) — đã có từ feature 013, khác hoàn toàn với ghim tin nhắn.
- **Màn hình riêng liệt kê mọi tin đã ghim** ngoài banner.
