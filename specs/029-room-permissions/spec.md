# Feature Specification: Quyền & cấu hình nhóm

**Feature Branch**: `029-room-permissions`

**Created**: 2026-08-02

**Status**: Draft

**Input**: User description: "Quyền & cấu hình nhóm cho tab Quản lý nhóm (đợt A) — 5 quyền cấu hình được cho thành viên thường, nhãn tin nhắn của trưởng/phó nhóm, và giới hạn lịch sử với thành viên mới."

## Bối cảnh

Màn hình "Quản lý nhóm" đã có sẵn giao diện đầy đủ, nhưng 9 trên 11 mục là vỏ rỗng: mỗi ô tick và mỗi công tắc chỉ đổi trạng thái hiển thị trong phiên, hiện thông báo "đang phát triển", rồi mất sạch khi đóng bảng mở lại. Không có gì được lưu, và không có gì thực sự chi phối ai được làm gì trong nhóm.

Hệ quả với người dùng: trưởng nhóm tưởng mình đã siết quyền nhưng thành viên vẫn làm được mọi thứ như cũ. Đây là kiểu hỏng nguy hiểm hơn cả việc thiếu tính năng — người dùng tin vào một lời hứa mà hệ thống không giữ.

Tính năng này biến 7 trong 9 mục vỏ rỗng đó thành cấu hình thật, có hiệu lực, lưu bền và đồng bộ tới mọi thiết bị. Hai mục còn lại ("Chế độ phê duyệt thành viên mới", "Cho phép dùng link tham gia nhóm") cùng mục "Chặn khỏi nhóm" nằm ngoài phạm vi và phải được trình bày trung thực là chưa dùng được.

## Clarifications

### Session 2026-08-02

- Q: Khi tắt cờ "Gửi tin nhắn", thành viên thường còn làm được gì? → A: Chỉ chặn tin nhắn; thả cảm xúc, bỏ phiếu bình chọn, trả lời Q&A vẫn được (FR-013a).
- Q: Giới hạn lịch sử có áp cho ghi chú/bình chọn/nhắc hẹn tạo trước mốc tham gia không? → A: Có, ẩn tất cả theo mốc tham gia (FR-020a).
- Q: Đổi cấu hình có sinh tin nhắn hệ thống không? → A: Chỉ hai thay đổi nặng nhất — khoá/mở gửi tin và bật/tắt đọc lịch sử (FR-024a, FR-024b).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Trưởng nhóm siết quyền của thành viên (Priority: P1)

Trưởng nhóm mở "Quản lý nhóm", tắt các quyền không muốn thành viên thường tự ý làm (đổi tên nhóm, ghim nội dung, tạo ghi chú, tạo bình chọn). Từ lúc đó, thành viên thường không còn thấy các nút tương ứng; nếu họ vẫn cố thực hiện bằng cách nào đó, hệ thống từ chối và nói rõ vì sao. Trưởng và phó nhóm không bị các cờ này chi phối — họ luôn làm được.

**Why this priority**: Đây là lời hứa trung tâm của cả màn hình. Không có nó, mọi thứ còn lại chỉ là trang trí. Riêng phần này đã tự đứng được như một sản phẩm hoàn chỉnh.

**Independent Test**: Tắt quyền "Tạo mới bình chọn", đăng nhập bằng một tài khoản thành viên thường ở thiết bị khác, xác nhận không tạo được bình chọn và nhận thông báo rõ ràng; bật lại thì tạo được ngay.

**Acceptance Scenarios**:

1. **Given** trưởng nhóm đang ở màn Quản lý nhóm, **When** tắt quyền "Tạo mới bình chọn", **Then** cấu hình được lưu và giữ nguyên sau khi đóng mở lại màn hình, đăng xuất đăng nhập, hoặc mở trên thiết bị khác.
2. **Given** quyền "Tạo mới bình chọn" đã tắt, **When** một thành viên thường mở nhóm, **Then** lối vào tạo bình chọn không còn hiển thị với họ.
3. **Given** quyền "Tạo mới bình chọn" đã tắt, **When** một thành viên thường vẫn gửi yêu cầu tạo bình chọn (ví dụ từ màn hình đã mở sẵn từ trước), **Then** hệ thống từ chối và trả lời bằng lý do người thường đọc hiểu được.
4. **Given** quyền "Tạo mới bình chọn" đã tắt, **When** phó nhóm tạo bình chọn, **Then** thành công — cờ chỉ áp cho thành viên thường.
5. **Given** một thành viên đang mở nhóm, **When** trưởng nhóm tắt một quyền, **Then** giao diện của thành viên đó cập nhật trong vài giây mà không cần thao tác gì thêm.
6. **Given** trưởng nhóm vừa tắt quyền "Ghim tin nhắn, ghi chú, bình chọn", **When** xem lại các nội dung đã được ghim từ trước, **Then** chúng vẫn còn nguyên — cờ chỉ chi phối hành động ghim mới, không dọn dẹp quá khứ.

---

### User Story 2 - Khoá nhóm, chỉ trưởng/phó nhóm được gửi tin (Priority: P1)

Khi nhóm cần yên tĩnh (thông báo một chiều, hoặc đang có tranh cãi), trưởng nhóm tắt quyền "Gửi tin nhắn". Thành viên thường thấy ô soạn tin bị vô hiệu kèm câu giải thích ngay tại chỗ, thay vì gõ xong mới bị từ chối.

**Why this priority**: Đây là quyền tác động mạnh nhất tới luồng chính của ứng dụng và là quyền duy nhất hiện chưa có bất kỳ cơ chế nào ở phía sau. Nó cũng dễ gây bực bội nhất nếu làm nửa vời (cho gõ rồi mới báo lỗi).

**Independent Test**: Tắt "Gửi tin nhắn", quan sát ô soạn tin của thành viên thường chuyển sang trạng thái vô hiệu kèm lý do; trưởng nhóm vẫn gửi được; bật lại thì ô soạn hoạt động ngay.

**Acceptance Scenarios**:

1. **Given** quyền "Gửi tin nhắn" đã tắt, **When** thành viên thường mở nhóm, **Then** ô soạn tin bị vô hiệu và hiển thị lý do ngắn gọn tại chỗ.
2. **Given** quyền "Gửi tin nhắn" đã tắt, **When** trưởng hoặc phó nhóm mở nhóm, **Then** họ gửi tin bình thường.
3. **Given** một thành viên thường đang gõ dở tin nhắn, **When** trưởng nhóm tắt quyền "Gửi tin nhắn", **Then** ô soạn chuyển sang vô hiệu và nội dung đang gõ dở không bị mất trắng không báo trước.
4. **Given** quyền "Gửi tin nhắn" đã tắt, **When** một thành viên thường gửi tin từ thiết bị chưa kịp nhận cấu hình mới, **Then** hệ thống từ chối, tin hiện trạng thái gửi thất bại kèm lý do, và không tin nào lọt vào nhóm.
5. **Given** nhóm đang khoá, **When** trưởng nhóm bật lại quyền "Gửi tin nhắn", **Then** thành viên gửi được ngay mà không cần khởi động lại ứng dụng.
6. **Given** nhóm đang khoá và có một bình chọn đang mở, **When** thành viên thường bỏ phiếu hoặc thả cảm xúc lên tin nhắn, **Then** thành công — khoá chỉ chặn tin nhắn.
7. **Given** trưởng nhóm khoá nhóm, **When** thành viên mở nhóm, **Then** hàng tin có một thông báo cho biết nhóm vừa bị khoá gửi tin.

---

### User Story 3 - Phân biệt tin nhắn của trưởng/phó nhóm (Priority: P2)

Trong nhóm đông, thông báo quan trọng của trưởng nhóm dễ trôi lẫn giữa các tin trò chuyện. Bật "Đánh dấu tin nhắn từ trưởng/phó nhóm" để tin của họ mang nhãn phân biệt, ai cũng nhận ra ngay ai đang nói với tư cách gì.

**Why this priority**: Cải thiện rõ rệt khả năng đọc lướt nhóm đông, nhưng không ai bị chặn việc gì nếu chưa có nó.

**Independent Test**: Bật công tắc, gửi một tin bằng tài khoản trưởng nhóm và một tin bằng tài khoản thành viên, xác nhận chỉ tin của trưởng nhóm mang nhãn; tắt công tắc thì nhãn biến mất ở mọi thiết bị.

**Acceptance Scenarios**:

1. **Given** công tắc đã bật, **When** trưởng nhóm gửi tin, **Then** tin đó hiển thị nhãn phân biệt vai trò với mọi thành viên.
2. **Given** công tắc đã bật, **When** phó nhóm gửi tin, **Then** tin mang nhãn tương ứng vai trò phó nhóm.
3. **Given** công tắc đã tắt, **When** xem lại lịch sử nhóm, **Then** không tin nào mang nhãn, kể cả tin gửi trong lúc công tắc còn bật.
4. **Given** một thành viên được nâng lên phó nhóm, **When** xem lại các tin họ gửi từ trước lúc được nâng, **Then** nhãn phản ánh vai trò hiện tại của người gửi, nhất quán trên mọi thiết bị.

---

### User Story 4 - Thành viên mới không đọc được chuyện cũ (Priority: P2)

Nhóm đã trò chuyện nhiều tháng, nay thêm người mới. Trưởng nhóm tắt "Cho phép thành viên mới đọc tin nhắn gần nhất" để người mới chỉ thấy nội dung từ lúc họ tham gia trở đi.

**Why this priority**: Nhu cầu riêng tư có thật và là mặc định của nhiều nền tảng nhóm, nhưng chỉ phát huy khi nhóm đã có lịch sử đáng kể.

**Independent Test**: Trong nhóm đã có tin cũ, tắt công tắc rồi thêm một thành viên mới, xác nhận họ chỉ thấy tin phát sinh từ thời điểm được thêm.

**Acceptance Scenarios**:

1. **Given** công tắc đã tắt, **When** một người được thêm vào nhóm, **Then** họ chỉ đọc được tin nhắn phát sinh từ thời điểm được thêm trở đi.
2. **Given** công tắc đã tắt và người mới đã vào nhóm, **When** trưởng nhóm bật lại công tắc, **Then** người đó đọc được toàn bộ lịch sử — cấu hình được đánh giá tại thời điểm đọc, không đóng băng theo lúc tham gia.
3. **Given** công tắc đã tắt, **When** một thành viên cũ đang ở trong nhóm từ trước xem lịch sử, **Then** họ vẫn thấy đầy đủ như cũ — cờ chỉ giới hạn theo mốc tham gia của từng người.
4. **Given** một người từng rời nhóm và nay được thêm lại, **When** họ mở nhóm với công tắc đang tắt, **Then** họ chỉ thấy tin từ lần tham gia gần nhất trở đi.
5. **Given** công tắc đã tắt và nhóm có ghi chú, bình chọn, nhắc hẹn tạo từ trước, **When** thành viên mới mở bảng thông tin nhóm, **Then** không thấy các nội dung tạo trước mốc tham gia của mình.

---

### User Story 5 - Không hứa những gì chưa làm được (Priority: P3)

Ba mục chưa triển khai ("Chế độ phê duyệt thành viên mới", "Cho phép dùng link tham gia nhóm", "Chặn khỏi nhóm") phải được trình bày rõ là chưa dùng được, thay vì trông y hệt các mục đã hoạt động.

**Why this priority**: Không thêm năng lực nào, nhưng loại bỏ tình huống người dùng tin rằng mình đã bật một thứ vốn không tồn tại — đúng vấn đề mà tính năng này sinh ra để sửa.

**Independent Test**: Mở màn Quản lý nhóm, xác nhận ba mục đó không thể bật/tắt được và trạng thái "chưa dùng được" của chúng là hiển nhiên với người dùng.

**Acceptance Scenarios**:

1. **Given** trưởng nhóm mở màn Quản lý nhóm, **When** nhìn ba mục ngoài phạm vi, **Then** chúng hiện diện ở trạng thái vô hiệu kèm dấu hiệu cho biết sắp có, và không đánh lừa rằng đang bật hay đang tắt.
2. **Given** trưởng nhóm chạm vào một trong ba mục đó, **When** thao tác diễn ra, **Then** không có gì thay đổi và không có thông báo hứa hẹn sai.

---

### Edge Cases

- **Bị hạ quyền giữa chừng**: một phó nhóm đang mở màn Quản lý nhóm thì bị hạ xuống thành viên thường. Màn hình phải rời khỏi trạng thái chỉnh sửa được, và thao tác lưu gửi đi sau đó bị từ chối.
- **Hai người sửa cùng lúc**: trưởng nhóm và phó nhóm cùng đổi cấu hình trong vài giây. Kết quả cuối phải xác định được và giống nhau trên mọi thiết bị, không có thiết bị nào hiển thị trạng thái đã chết.
- **Thiết bị vừa online sau thời gian dài offline**: cấu hình hiển thị phải là bản mới nhất, không phải bản cũ còn lưu trong máy.
- **Tin nhắn đang gửi dở khi nhóm bị khoá**: tin đã rời khỏi thiết bị nhưng chưa tới nơi phải bị từ chối và hiện thất bại, không được im lặng biến mất.
- **Nhóm không còn quản trị viên nào**: cấu hình vẫn còn hiệu lực và không rơi vào trạng thái không ai sửa được vĩnh viễn.
- **Nội dung đã ghim trước khi tắt quyền ghim**: giữ nguyên, không tự gỡ.
- **Cuộc trò chuyện 1-1**: không có khái niệm cấu hình này; mọi thứ hoạt động y như trước.
- **Người tạo nội dung muốn tự sửa/xoá nội dung của mình** (ghi chú, bình chọn họ tạo) khi quyền tạo mới đã bị tắt: quyền tạo mới và quyền quản lý nội dung sẵn có là hai chuyện khác nhau.

## Requirements *(mandatory)*

### Functional Requirements

**Lưu trữ & vòng đời cấu hình**

- **FR-001**: Mỗi nhóm PHẢI có một bộ cấu hình riêng gồm 7 mục nêu trong tính năng này, lưu bền và tồn tại qua khởi động lại ứng dụng, đổi thiết bị, đăng xuất đăng nhập.
- **FR-002**: Mọi nhóm đang tồn tại PHẢI nhận giá trị mặc định sao cho hành vi quan sát được của chúng không thay đổi so với trước khi có tính năng này.
- **FR-003**: Nhóm tạo mới PHẢI nhận cùng bộ giá trị mặc định như FR-002 — không có nhóm nào chạy theo luật khác nhóm nào.

Bộ mặc định, suy ra từ hành vi đang chạy hôm nay:

| Mục | Mặc định | Vì sao |
|---|---|---|
| Thay đổi tên & ảnh đại diện của nhóm | **TẮT** | Hôm nay chỉ quản trị viên đổi được. Bật mặc định là nới lỏng âm thầm cho mọi nhóm đang chạy. |
| Ghim tin nhắn, ghi chú, bình chọn | BẬT | Hôm nay mọi thành viên ghim tin nhắn được. |
| Tạo mới ghi chú, nhắc hẹn | BẬT | Hôm nay mọi thành viên tạo được. |
| Tạo mới bình chọn | BẬT | Hôm nay mọi thành viên tạo được. |
| Gửi tin nhắn | BẬT | Hôm nay không có cơ chế cấm gửi. |
| Đánh dấu tin nhắn từ trưởng/phó nhóm | BẬT | Năng lực mới, không có hành vi cũ để bảo toàn; theo ảnh mẫu. |
| Cho phép thành viên mới đọc tin nhắn gần nhất | BẬT | Hôm nay thành viên mới thấy toàn bộ lịch sử. |

Hệ quả cần chấp nhận: ô "Thay đổi tên & ảnh đại diện của nhóm" mở ra sẽ không tick trong khi bốn ô còn lại tick — lệch ảnh mẫu Zalo. Đây là lựa chọn có chủ ý: bảo toàn hành vi nhóm đang chạy được ưu tiên hơn khớp ảnh.
- **FR-004**: Cấu hình CHỈ áp dụng cho nhóm. Cuộc trò chuyện 1-1 không có cấu hình này và không đổi hành vi.

**Ai được xem, ai được sửa**

- **FR-005**: Mọi thành viên PHẢI đọc được cấu hình hiện tại của nhóm mình, vì giao diện của họ phụ thuộc vào đó.
- **FR-006**: Chỉ trưởng nhóm và phó nhóm được thay đổi cấu hình. Thành viên thường chỉ đọc.
- **FR-007**: Người không có quyền sửa mà vẫn gửi yêu cầu thay đổi PHẢI bị từ chối, kèm lý do đọc hiểu được.
- **FR-008**: Trưởng nhóm và phó nhóm KHÔNG bị 5 cờ quyền chi phối — họ luôn thực hiện được các hành động tương ứng bất kể cờ bật hay tắt.

**Hiệu lực của từng quyền**

- **FR-009**: Cờ "Thay đổi tên & ảnh đại diện của nhóm" PHẢI quyết định thành viên thường có đổi được tên nhóm và ảnh nhóm hay không. Hai hành động này đi cùng một cờ.
- **FR-010**: Cờ "Ghim tin nhắn, ghi chú, bình chọn" PHẢI chi phối cả ba loại ghim theo đúng một quy tắc: bật thì mọi thành viên ghim được cả ba loại, tắt thì chỉ quản trị viên. Hiện ba loại đang theo ba quy tắc khác nhau; sự thiếu nhất quán đó chấm dứt tại đây.
- **FR-010a**: Hệ quả của FR-010: quyền ghim ghi chú được nới ra so với hiện tại — trước đây chỉ người tạo ghi chú hoặc quản trị viên mới ghim được ghi chú đó. Đây là thay đổi hành vi có chủ ý, là ngoại lệ duy nhất của FR-002, đánh đổi lấy một nhãn trên giao diện nói đúng nghĩa đen điều nó làm.
- **FR-011**: Cờ "Tạo mới ghi chú, nhắc hẹn" PHẢI quyết định thành viên thường có tạo được ghi chú và nhắc hẹn hay không.
- **FR-012**: Cờ "Tạo mới bình chọn" PHẢI quyết định thành viên thường có tạo được bình chọn hay không.
- **FR-013**: Cờ "Gửi tin nhắn" khi tắt PHẢI khiến thành viên thường không gửi được bất kỳ loại tin nhắn nào vào nhóm (chữ, ảnh, tệp, nhãn dán, chuyển tiếp).
- **FR-013a**: Cờ đó CHỈ chặn tin nhắn. Các hành động phản hồi lên nội dung đã có — thả cảm xúc, bỏ phiếu bình chọn đang mở, trả lời Q&A — vẫn thực hiện được. Nhãn trên giao diện nói "gửi tin nhắn" thì hệ thống chặn đúng tin nhắn, không hơn.
- **FR-014**: Các cờ quyền CHỈ chi phối hành động mới. Nội dung đã tạo hoặc đã ghim từ trước không bị gỡ, ẩn hay đổi khi cờ thay đổi.
- **FR-015**: Quyền tạo mới nội dung và quyền sửa/xoá nội dung sẵn có là độc lập. Tắt quyền tạo mới KHÔNG tước đi khả năng người tạo tự quản lý nội dung họ đã tạo.

**Hai công tắc hiển thị**

- **FR-016**: Khi "Đánh dấu tin nhắn từ trưởng/phó nhóm" bật, tin nhắn PHẢI mang nhãn phân biệt theo vai trò hiện tại của người gửi, hiển thị nhất quán với mọi thành viên.
- **FR-017**: Khi công tắc đó tắt, KHÔNG tin nhắn nào mang nhãn, kể cả tin gửi trong lúc công tắc còn bật.
- **FR-018**: Khi "Cho phép thành viên mới đọc tin nhắn gần nhất" tắt, mỗi thành viên CHỈ đọc được nội dung phát sinh từ thời điểm họ tham gia nhóm lần gần nhất trở đi.
- **FR-019**: Giới hạn ở FR-018 PHẢI được đánh giá tại thời điểm đọc, không đóng băng lúc tham gia — bật lại công tắc thì lịch sử mở lại cho mọi người.
- **FR-020**: Giới hạn ở FR-018 PHẢI áp dụng nhất quán ở mọi nơi nội dung cũ có thể lộ ra: danh sách tin nhắn, tìm kiếm, nội dung được ghim, trích dẫn trả lời, và bản xem trước ở danh sách hội thoại.
- **FR-020a**: Giới hạn ở FR-018 PHẢI áp cho cả ghi chú, bình chọn và nhắc hẹn tạo trước mốc tham gia, không chỉ tin nhắn. Chặn hàng tin mà vẫn để lộ danh sách ghi chú cũ là thủng lời hứa ở đúng chỗ chứa thông tin nhạy cảm nhất của nhóm.

**Thực thi & đồng bộ**

- **FR-021**: Việc từ chối hành động không được phép PHẢI do phía máy chủ quyết định. Việc ẩn nút ở ứng dụng chỉ là trải nghiệm, không phải hàng rào — ứng dụng bản cũ hoặc màn hình mở sẵn từ trước vẫn phải bị chặn.
- **FR-022**: Khi cấu hình đổi, mọi thiết bị đang mở nhóm PHẢI cập nhật giao diện trong vòng vài giây mà người dùng không cần thao tác gì.
- **FR-023**: Mọi từ chối do thiếu quyền PHẢI kèm thông điệp tiếng Việt nói rõ hành động nào bị chặn và vì sao, không phải lỗi kỹ thuật chung chung.
- **FR-024**: Quyết định về quyền PHẢI dựa trên vai trò tại thời điểm xử lý yêu cầu, không dựa trên vai trò lúc màn hình được mở.
- **FR-024a**: Hai thay đổi cấu hình PHẢI sinh thông báo trong hàng tin của nhóm: khoá/mở quyền gửi tin, và bật/tắt cho thành viên mới đọc lịch sử. Đây là hai thay đổi thành viên cảm nhận trực tiếp mà không có cách nào tự suy ra nguyên nhân.
- **FR-024b**: Năm cờ còn lại KHÔNG sinh thông báo. Chúng chỉ làm mất một nút khỏi giao diện, và báo hết sẽ biến hàng tin thành nhật ký quản trị.

**Trung thực về phạm vi**

- **FR-025**: Ba mục ngoài phạm vi PHẢI ở trạng thái vô hiệu, kèm dấu hiệu cho biết chưa dùng được, và không được tạo cảm giác chúng đang bật hoặc đang tắt.

### Key Entities

- **Cấu hình nhóm**: bộ 7 lựa chọn bật/tắt gắn với đúng một nhóm, mô tả điều thành viên thường được phép làm và cách nội dung nhóm hiển thị. Có mặc định rõ ràng, sửa được bởi người có quyền, đọc được bởi mọi thành viên.
- **Vai trò trong nhóm**: trưởng nhóm (người duy nhất, có toàn quyền), phó nhóm (không bị các cờ quyền giới hạn), thành viên thường (chịu chi phối của các cờ). Vai trò đã tồn tại từ trước; tính năng này chỉ gắn thêm ý nghĩa cho nó.
- **Mốc tham gia của thành viên**: thời điểm một người gia nhập nhóm lần gần nhất; là ranh giới lịch sử khi công tắc đọc tin cũ bị tắt. Đã tồn tại từ trước.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% các mục bật/tắt hiển thị trong màn Quản lý nhóm hoặc có hiệu lực thật, hoặc được đánh dấu rõ là chưa dùng được — không còn mục nào trông như đang hoạt động mà thực chất không làm gì.
- **SC-002**: Cấu hình do trưởng nhóm đặt tồn tại qua đóng mở màn hình, khởi động lại ứng dụng và đổi thiết bị, với tỉ lệ 100%.
- **SC-003**: Thay đổi cấu hình phản ánh trên thiết bị của thành viên khác trong vòng 5 giây khi có kết nối bình thường.
- **SC-004**: Không hành động nào bị cấm lọt qua được, kể cả khi thực hiện từ ứng dụng bản cũ hoặc màn hình mở sẵn trước khi cấu hình đổi — 0 trường hợp lọt trong bộ kiểm thử.
- **SC-005**: Sau khi cập nhật, toàn bộ nhóm đang tồn tại giữ nguyên hành vi quan sát được — 0 báo cáo về việc mất khả năng làm điều vốn làm được.
- **SC-006**: Khi nhóm bị khoá gửi tin, thành viên thường nhận biết được lý do ngay tại ô soạn tin, không cần thử gửi mới biết.
- **SC-007**: Khi công tắc đọc lịch sử bị tắt, thành viên mới không truy cập được nội dung cũ qua bất kỳ đường nào — kiểm chứng trên toàn bộ các lối lộ nội dung nêu ở FR-020 và FR-020a.
- **SC-008**: Khoá nhóm không làm hỏng nội dung tương tác đang mở: 100% bình chọn đang mở vẫn bỏ phiếu được trong lúc nhóm bị khoá.

## Assumptions

- Mô hình vai trò hiện có (trưởng nhóm là người tạo hoặc người được chuyển quyền; phó nhóm là quản trị viên khác) được giữ nguyên; tính năng này không thêm cấp vai trò mới.
- Mặc định của các cờ suy ra từ hành vi đang chạy (bảng ở FR-003), trừ đúng một ngoại lệ có chủ ý ghi ở FR-010a.
- Nhãn vai trò phản ánh vai trò hiện tại của người gửi chứ không phải vai trò lúc gửi — đơn giản hơn cho người đọc và không cần lưu lịch sử vai trò.
- Người dùng đã quen mô hình nhóm kiểu Zalo, nên thuật ngữ "trưởng nhóm"/"phó nhóm" giữ nguyên như phần còn lại của ứng dụng.
- Ba mục ngoài phạm vi sẽ được triển khai ở các tính năng sau; chỗ dành cho chúng trong giao diện được giữ nguyên vị trí.

## Quyết định đã chốt

Ba điểm dưới đây từng có nhiều cách hiểu hợp lý; đã chốt ngày 2026-08-02, ghi lại kèm cái giá phải trả để lần sau không phải tranh luận lại.

### QĐ-1 — Cả trưởng nhóm và phó nhóm được đổi cấu hình

Khớp lối vào đang có: nút "Quản lý nhóm" hiện mở cho mọi quản trị viên, nên không phải dựng thêm tầng phân quyền nào trong giao diện.

**Cái giá**: phó nhóm có thể tự nới quyền cho mình, hoặc siết quyền cả nhóm, mà trưởng nhóm không hay biết. Chấp nhận được vì phó nhóm vốn đã kick được thành viên và đổi được vai trò người khác — quyền đó còn nặng hơn. Nếu sau này cần nhật ký thay đổi cấu hình, đó là tính năng riêng.

### QĐ-2 — "Thay đổi tên & ảnh đại diện" mặc định TẮT

Bảo toàn hành vi nhóm đang chạy được ưu tiên hơn khớp ảnh mẫu.

**Cái giá**: màn hình mở ra sẽ có một ô không tick giữa bốn ô tick, trông lệch ảnh Zalo. Đổi lại, không nhóm nào đang chạy bị nới quyền âm thầm sau khi cập nhật.

### QĐ-3 — Cờ "Ghim" áp một luật duy nhất cho cả ba loại

Nhãn trên giao diện nói gì thì hệ thống làm đúng thế: bật là mọi thành viên ghim được cả ba loại, tắt là chỉ quản trị viên.

**Cái giá**: quyền ghim ghi chú nới ra so với hiện tại (xem FR-010a) — ngoại lệ duy nhất của nguyên tắc "không đổi hành vi hiện tại". Chấp nhận vì lựa chọn còn lại là để một ô tick duy nhất che giấu ba luật khác nhau bên dưới, thứ người dùng không có cách nào đoán ra.
