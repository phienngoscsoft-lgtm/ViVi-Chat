# Feature Specification: Sticker cá nhân ("Sticker của tôi")

**Feature Branch**: `039-personal-sticker`

**Created**: 2026-10-01

**Status**: Draft

**Input**: User description: "Sticker cá nhân: mỗi người dùng tự tạo sticker riêng từ ảnh của mình và gửi trong chat 1:1 lẫn nhóm. Tab 'Của tôi' trong bảng chọn sticker, 'Lưu thành sticker' từ tin ảnh/sticker, xoá = ẩn khỏi bộ sưu tập, giới hạn 100 sticker / 30 lượt tạo mỗi ngày / ảnh 512px ≤ 500KB, máy chủ xử lý tối đa 2 ảnh cùng lúc, file nằm trong kho đang được sao lưu."

## Bối cảnh

Ứng dụng đã có sticker hệ thống (feature 011): các bộ sticker do quản trị nạp sẵn, tin nhắn sticker tham chiếu sticker theo mã, bong bóng hiện "Sticker không khả dụng" khi sticker không còn. Bảng chọn hợp nhất sticker/emoji/GIF dùng chung cho desktop và mobile, có mục "Gần đây". Chuyển tiếp tin sticker giữ nguyên sticker gốc.

Người dùng quen Zalo muốn có sticker của riêng mình: ảnh mặt đồng nghiệp, ảnh thú cưng, ảnh chế nội bộ. Hiện tại cách duy nhất là gửi ảnh thường. Ảnh thường hiện thành khung ảnh có viền, bấm vào mở trình xem ảnh, và mỗi lần gửi lại phải đi tìm ảnh trong máy.

Tính năng này cho mỗi người một bộ "Sticker của tôi". Họ tạo sticker từ ảnh trong máy hoặc lưu từ ảnh/sticker trong cuộc trò chuyện, rồi gửi như sticker hệ thống. Các quy tắc xoá, dung lượng và tải máy chủ đã được người dùng chốt trước khi viết spec (xem Clarifications).

## Clarifications

### Session 2026-10-01

- Q: Xoá sticker khỏi bộ sưu tập thì tin đã gửi có còn hiện không? → A: Còn. Xoá chỉ là ẩn khỏi bộ sưu tập của chính mình; tin đã gửi ở mọi cuộc trò chuyện vẫn hiện sticker như cũ, giống Zalo/Telegram (người dùng chốt).
- Q: Vậy file của sticker bị xoá có nằm mãi trên kho không? → A: Chỉ file đã từng được dùng trong tin nhắn mới phải giữ. Sticker chưa từng gửi lần nào thì xoá hẳn file ngay, trừ khi còn sticker khác dùng chung file đó (người dùng chốt).
- Q: Ai được gửi sticker cá nhân? → A: Chỉ chủ sở hữu được gửi nó như một tin mới. Người khác xem được, chuyển tiếp được tin chứa nó, và có thể "Lưu thành sticker" để có bản của riêng họ (người dùng chốt).
- Q: Giới hạn số lượng và kích thước? → A: 100 sticker đang có, 30 lượt tạo mỗi ngày, ảnh sau xử lý cạnh dài 512px và ≤ 500KB. Mọi con số đều cấu hình được (người dùng chốt).
- Q: Máy chủ có phải tự xử lý ảnh không, có ảnh hưởng hiệu năng không? → A: Có. Ứng dụng thu nhỏ trước khi tải lên, máy chủ luôn kiểm lại và chặn "bom ảnh". Mỗi sticker chỉ xử lý một lần lúc tạo, tối đa 2 ảnh cùng lúc, yêu cầu thứ 3 xếp hàng (người dùng chốt).
- Q: Giới hạn "≤ 4096×4096, ≤ 5MB" áp cho ảnh nào? → A: Cho dữ liệu gửi lên máy chủ, không phải ảnh người dùng chọn trong máy. Ảnh chụp điện thoại hiện nay thường vượt 4096 điểm ảnh và 5MB (máy 48MP cho ảnh khoảng 8000×6000). Nếu áp giới hạn đó cho ảnh chọn thì người dùng bị từ chối ảnh chụp bình thường. Ứng dụng tự thu nhỏ mọi ảnh dưới trần chống bom ảnh 100 megapixel, giống avatar (tự chọn theo khuyến nghị: chỉnh lại diễn đạt của con số đã thống nhất, không đổi trần).
- Q: Ảnh sticker cá nhân có cần đăng nhập mới xem được không? → A: Không. Ảnh nằm ở đường dẫn ngẫu nhiên không đoán được, cùng mức bảo vệ với avatar và sticker hệ thống hiện nay. Đổi lại, ảnh cache được lâu dài và không phải ký lại đường dẫn (tự chọn theo khuyến nghị).
- Q: "Mỗi ngày" trong giới hạn 30 lượt tính thế nào? → A: Theo ngày lịch ở một múi giờ cấu hình được, mặc định giờ Việt Nam. Sang ngày mới thì đếm lại từ 0. Xoá sticker không trả lại lượt đã dùng. Không dùng múi giờ của máy chủ: máy chủ chạy giờ UTC, nên "ngày mới" sẽ bắt đầu lúc 7 giờ sáng (tự chọn theo khuyến nghị, chỉnh lúc lên plan).
- Q: "Lưu thành sticker" có trong trình xem ảnh không? → A: Bản này chưa. Lối vào là menu thao tác của tin (chuột phải / nhấn giữ). Mỗi ảnh trong cụm ảnh là một tin riêng có menu riêng, nên vẫn lưu được từng ảnh. Trình xem ảnh trên máy tính chạy ở cửa sổ riêng, thêm thao tác vào đó tốn công gấp nhiều lần (tự chọn theo khuyến nghị, chỉnh lúc lên plan).
- Q: Tạo lại một sticker mình đã xoá trước đó (cùng ảnh) thì sao? → A: Khôi phục sticker cũ về đầu bộ sưu tập thay vì tạo bản mới. Lần khôi phục vẫn tính 1 lượt tạo trong ngày (tự chọn theo khuyến nghị).
- Q: Ảnh quá dài hoặc quá dẹt (vd ảnh chụp màn hình cuộn) thì sao? → A: Tỉ lệ cạnh dài/cạnh ngắn tối đa 4:1. Bước cắt ảnh giữ khung trong giới hạn này, máy chủ từ chối dữ liệu vượt (tự chọn theo khuyến nghị).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Tạo sticker từ ảnh trong máy và gửi (Priority: P1)

Lan mở bảng chọn sticker, vào tab "Của tôi" và thấy lời mời "Chưa có sticker nào, bấm + để tạo từ ảnh của bạn". Lan bấm "+", chọn ảnh chú mèo trong máy, kéo khung cắt lấy phần mặt mèo rồi bấm "Tạo". Vài giây sau sticker mới hiện ở đầu tab "Của tôi". Lan bấm vào sticker, nó được gửi vào nhóm như một sticker bình thường: không viền, không khung ảnh, cùng cỡ với sticker hệ thống.

**Why this priority**: Đây là toàn bộ giá trị cốt lõi. Riêng phần này đã là một tính năng dùng được: người dùng có sticker của riêng mình và gửi được ở mọi cuộc trò chuyện.

**Independent Test**: Đăng nhập một tài khoản chưa có sticker cá nhân. Tạo một sticker từ ảnh trong máy, gửi vào một cuộc trò chuyện 1:1 và một nhóm. Kiểm tra người nhận thấy sticker hiển thị giống sticker hệ thống.

**Acceptance Scenarios**:

1. **Given** Lan chưa có sticker cá nhân nào, **When** Lan mở tab "Của tôi", **Then** tab hiện lời mời tạo sticker kèm nút "+".
2. **Given** Lan đã chọn một ảnh JPG chụp từ điện thoại (8000×6000, 12MB), **When** Lan xác nhận vùng cắt và bấm "Tạo", **Then** sticker xuất hiện ở đầu tab "Của tôi". Ảnh lưu trữ có cạnh dài 512 điểm ảnh, đúng chiều xoay của ảnh gốc.
3. **Given** Lan chọn một ảnh PNG có nền trong suốt, **When** sticker được tạo, **Then** phần nền trong suốt vẫn trong suốt khi hiển thị trong bong bóng chat (không bị tô đen hoặc trắng).
4. **Given** Lan có sticker cá nhân S, **When** Lan bấm S trong cuộc trò chuyện với Minh, **Then** Minh nhận được tin sticker realtime như sticker hệ thống, và S xuất hiện ở đầu mục "Gần đây" của Lan.
5. **Given** Lan vừa tạo sticker trên điện thoại, **When** Lan mở bảng chọn trên máy tính, **Then** sticker đó có trong tab "Của tôi" trên máy tính.
6. **Given** Lan đang tải sticker lên thì mất mạng, **When** việc tải lên thất bại, **Then** Lan thấy thông báo lỗi thân thiện kèm cách thử lại, bộ sưu tập không có sticker hỏng/trống, và lượt tạo trong ngày không bị trừ.

---

### User Story 2 - Lưu ảnh hoặc sticker trong cuộc trò chuyện thành sticker của mình (Priority: P2)

Minh gửi vào nhóm một sticker cá nhân tự tạo rất hài. Lan nhấn giữ (mobile) hoặc chuột phải (desktop) vào sticker đó và chọn "Lưu thành sticker". Sticker được thêm vào "Của tôi" của Lan, và từ giờ Lan gửi được nó như sticker của chính mình. Tương tự, Lan có thể lưu một ảnh ai đó gửi trong chat thành sticker, qua đúng bước cắt ảnh như User Story 1.

**Why this priority**: Đây là cách sticker lan truyền trong Zalo và là nguồn sticker chính của đa số người dùng, vì người tự tạo luôn là thiểu số. Phần này cần User Story 1 có trước (đã có bộ sưu tập để lưu vào).

**Independent Test**: Tài khoản A gửi một sticker cá nhân và một ảnh vào nhóm. Tài khoản B lưu cả hai thành sticker, rồi gửi chúng vào một cuộc trò chuyện khác. Kiểm tra kho lưu trữ chỉ có thêm đúng một file mới (cho ảnh), còn sticker lưu từ sticker của A dùng chung file với A.

**Acceptance Scenarios**:

1. **Given** Minh gửi sticker cá nhân M vào nhóm, **When** Lan chọn "Lưu thành sticker" trên tin đó, **Then** M xuất hiện ở đầu "Của tôi" của Lan ngay lập tức, không qua bước cắt ảnh, và kho lưu trữ không có thêm file nào.
2. **Given** Minh gửi một tin ảnh, **When** Lan chọn "Lưu thành sticker" trên ảnh đó, **Then** Lan được đưa tới bước cắt ảnh với ảnh đó, và sau khi bấm "Tạo" sticker xuất hiện như User Story 1.
3. **Given** Minh gửi nhiều ảnh liền nhau (hiện thành cụm ảnh), **When** Lan chuột phải / nhấn giữ đúng một ảnh trong cụm và chọn "Lưu thành sticker", **Then** chỉ ảnh đó được đưa vào bước cắt ảnh.
4. **Given** sticker M đã có trong "Của tôi" của Lan, **When** Lan chọn "Lưu thành sticker" trên M lần nữa, **Then** Lan thấy thông báo "Sticker đã có trong bộ sưu tập" và không bị trừ lượt.
5. **Given** tin là sticker hệ thống, video, tệp, GIF hoặc tin đã thu hồi, **When** Lan mở menu thao tác của tin, **Then** không có mục "Lưu thành sticker".
6. **Given** Lan không còn quyền xem một tin sticker (đã rời nhóm, tin đã thu hồi, lịch sử đã xoá ở phía Lan), **When** Lan cố lưu sticker đó (vd từ thiết bị chưa cập nhật), **Then** yêu cầu bị từ chối và không sticker nào được tạo.

---

### User Story 3 - Xoá sticker khỏi bộ sưu tập mà tin cũ vẫn còn (Priority: P2)

Bộ sưu tập của Lan có vài sticker cũ không dùng nữa. Lan nhấn giữ (mobile) hoặc chuột phải (desktop) vào một sticker trong "Của tôi", chọn "Xoá khỏi Sticker của tôi" và xác nhận. Sticker biến mất khỏi bảng chọn và khỏi "Gần đây". Những tin Lan đã gửi bằng sticker đó trước kia vẫn hiện bình thường ở cả phía Lan lẫn người nhận.

**Why this priority**: Không có xoá thì bộ sưu tập chạm trần 100 và người dùng bị kẹt. Nhưng cần User Story 1 có trước, và lần đầu dùng thì chưa cần ngay.

**Independent Test**: Gửi một sticker cá nhân cho người khác, rồi xoá nó khỏi bộ sưu tập. Kiểm tra tin cũ vẫn hiện ở cả hai phía. Tạo một sticker khác, xoá ngay khi chưa gửi, kiểm tra file của nó không còn trong kho lưu trữ.

**Acceptance Scenarios**:

1. **Given** Lan đã gửi sticker S cho Minh, **When** Lan xoá S khỏi "Của tôi", **Then** S biến mất khỏi bảng chọn và "Gần đây" của Lan; tin cũ chứa S vẫn hiện đúng ảnh ở phía Lan và phía Minh, kể cả trên máy mới chưa từng lưu cache.
2. **Given** Lan tạo sticker T và chưa gửi lần nào, **When** Lan xoá T, **Then** T biến mất và file của T bị xoá khỏi kho lưu trữ, trừ khi một sticker khác (của Lan hay người khác) đang dùng chung file đó.
3. **Given** Lan đã xoá S trên điện thoại, **When** Lan mở bảng chọn trên máy tính, **Then** S không còn trong "Của tôi" lẫn "Gần đây" trên máy tính.
4. **Given** máy tính của Lan chưa cập nhật và vẫn còn S trong "Gần đây", **When** Lan bấm gửi S từ đó, **Then** việc gửi bị từ chối với thông báo thân thiện "Sticker này đã bị xoá khỏi bộ sưu tập", và S được gỡ khỏi "Gần đây".
5. **Given** Minh đã lưu sticker S của Lan vào bộ sưu tập của Minh, **When** Lan xoá S, **Then** sticker của Minh không bị ảnh hưởng: vẫn hiện và vẫn gửi được.
6. **Given** Lan có 100 sticker, **When** Lan xoá 1 cái, **Then** Lan tạo thêm được 1 sticker (nếu còn lượt trong ngày).

---

### User Story 4 - Giới hạn rõ ràng và máy chủ không bị quá tải (Priority: P3)

Hệ thống chạy cả trên máy on-premise nhỏ (2GB RAM). Việc tạo sticker không được làm chậm chat hay cuộc gọi của người khác, và không ai dùng được tính năng này để làm đầy ổ đĩa hay làm sập máy chủ. Người dùng chạm giới hạn thì được báo rõ lý do và việc cần làm.

**Why this priority**: Người dùng bình thường không chạm tới giới hạn, nhưng thiếu lớp bảo vệ này thì một ảnh độc hại đủ làm sập máy chủ. Các giới hạn được kiểm ở mọi luồng tạo của User Story 1 và 2, nên chỉ có thể kiểm sau khi các luồng đó có.

**Independent Test**: Gửi thẳng lên máy chủ (bỏ qua ứng dụng) một ảnh "bom" khai 16000×16000 điểm ảnh, một file giả ảnh, một ảnh 6MB. Kiểm tra cả ba bị từ chối và máy chủ vẫn phục vụ chat bình thường. Tạo sticker tới lượt thứ 31 trong ngày và tới sticker thứ 101, kiểm tra thông báo giới hạn.

**Acceptance Scenarios**:

1. **Given** Lan đã có 100 sticker, **When** Lan bấm "+" hoặc "Lưu thành sticker", **Then** Lan thấy thông báo "Bộ sưu tập đã đủ 100 sticker, hãy xoá bớt để thêm mới" trước khi phải chọn ảnh.
2. **Given** Lan đã dùng 30 lượt tạo hôm nay, **When** Lan thử tạo hoặc lưu thêm, **Then** Lan thấy thông báo đã hết lượt hôm nay và thời điểm được tạo lại.
3. **Given** có người gửi thẳng lên máy chủ một file khai là ảnh nhưng nội dung không phải ảnh JPG/PNG/WebP, **When** máy chủ nhận, **Then** yêu cầu bị từ chối với lỗi định dạng và không có gì được lưu.
4. **Given** có người gửi thẳng lên máy chủ ảnh khai kích thước vượt 4096×4096 hoặc file vượt 5MB, **When** máy chủ nhận, **Then** yêu cầu bị từ chối trước khi ảnh được giải mã, và bộ nhớ máy chủ không tăng theo kích thước khai báo.
5. **Given** 2 ảnh sticker đang được xử lý, **When** yêu cầu thứ 3 tới, **Then** yêu cầu thứ 3 chờ tới lượt và hoàn tất bình thường, không báo lỗi. Chỉ khi phải chờ quá 30 giây, người dùng mới thấy "Máy chủ đang bận, vui lòng thử lại" (lượt không bị trừ).
6. **Given** ảnh sau khi thu về 512 điểm ảnh vẫn vượt 500KB (ảnh nhiều chi tiết có nền trong suốt), **When** hệ thống xử lý, **Then** hệ thống tự giảm kích thước tới khi vừa 500KB thay vì từ chối người dùng.

---

### Edge Cases

- **Ảnh nhỏ hơn 512 điểm ảnh**: giữ nguyên kích thước, không phóng to (phóng to chỉ làm mờ mà không thêm chi tiết).
- **Ảnh chụp dọc từ điện thoại** (có thông tin xoay EXIF): sticker hiện đúng chiều như người dùng thấy trong thư viện ảnh.
- **Ảnh động** (WebP động, PNG động): chỉ lấy khung hình đầu. Không chấp nhận GIF ở bản này. Bước cắt báo trước "sticker chỉ lấy khung hình đầu tiên nên sẽ không chuyển động"; chọn GIF thì bị từ chối ngay với thông báo sticker chỉ dùng ảnh tĩnh.
- **File không hợp lệ** khi chọn ảnh: mỗi nguyên nhân một câu báo riêng kèm việc cần làm — định dạng thiết bị không đọc được (gợi ý JPG, PNG, WebP), ảnh hỏng (gợi ý thử ảnh khác), ảnh vượt 100 megapixel (gợi ý ảnh nhỏ hơn).
- **Ảnh quá dài/dẹt** (vd ảnh chụp màn hình cuộn 1080×8000): khung cắt mặc định là vùng lớn nhất ở giữa ảnh, tỉ lệ không vượt 4:1. Người dùng kéo khung để chọn phần muốn lấy.
- **Hai thiết bị cùng tạo sticker một lúc khi chỉ còn 1 chỗ trống** (99/100): chỉ một yêu cầu thành công, yêu cầu kia nhận thông báo đã đủ 100. Tổng số không bao giờ vượt 100. Lượt tạo trong ngày cũng không bao giờ vượt 30, kể cả khi gửi đồng thời.
- **Gửi lặp do mạng chập chờn** (ứng dụng gửi lại cùng một yêu cầu tạo): chỉ tạo đúng 1 sticker và chỉ trừ 1 lượt.
- **Tạo lại sticker đã xoá** (cùng nội dung ảnh): sticker cũ được khôi phục lên đầu bộ sưu tập, không sinh bản trùng.
- **Hai người tải lên cùng một ảnh**: mỗi người có sticker riêng của mình, kho lưu trữ chỉ giữ một file.
- **Tin sticker đang nằm trong hàng đợi gửi** (máy mất mạng) thì người dùng xoá sticker đó: khi có mạng lại, tin bị từ chối với thông báo "Sticker này đã bị xoá khỏi bộ sưu tập", không gửi đi một tin hỏng.
- **Người khác cố gửi sticker cá nhân của Lan như tin mới** (gọi thẳng máy chủ bằng mã sticker): bị từ chối. Chuyển tiếp một tin có sẵn chứa sticker của Lan thì vẫn được.
- **Tài khoản của chủ sticker bị khoá hoặc rời công ty**: tin cũ chứa sticker của họ vẫn hiện bình thường. Người khác đã lưu sticker đó vẫn gửi được bản của mình.
- **Thu hồi một tin sticker cá nhân**: tuân theo luật thu hồi hiện có; bộ sưu tập không bị ảnh hưởng.
- **File ảnh của sticker bị mất trên kho** (sự cố lưu trữ): bong bóng hiện "Sticker không khả dụng" như sticker hệ thống, không treo hay vỡ giao diện.
- **Sticker cá nhân trong danh mục chung**: không bao giờ xuất hiện trong danh sách bộ sticker hệ thống của bất kỳ ai, kể cả chủ sở hữu.

## Requirements *(mandatory)*

### Functional Requirements

**Bộ sưu tập "Của tôi"**

- **FR-001**: Mỗi người dùng MUST có đúng một bộ sưu tập sticker cá nhân, khởi tạo ngầm khi tạo sticker đầu tiên. Bộ này MUST NOT xuất hiện trong danh mục sticker hệ thống của bất kỳ ai.
- **FR-002**: Bảng chọn sticker (desktop và mobile) MUST có mục "Của tôi" đứng ngay sau "Gần đây" và trước các bộ sticker hệ thống. Mục này liệt kê các sticker đang có của người dùng, mới nhất trước, kèm nút "+" để tạo mới.
- **FR-003**: Khi bộ sưu tập rỗng, mục "Của tôi" MUST hiện lời mời tạo sticker kèm nút "+", không để trống.
- **FR-004**: Bộ sưu tập MUST đồng nhất giữa mọi thiết bị của cùng người dùng. Sticker tạo, lưu hoặc xoá trên thiết bị này MUST được phản ánh trên thiết bị khác chậm nhất ở lần mở bảng chọn tiếp theo.

**Tạo sticker từ ảnh trong máy**

- **FR-005**: Người dùng MUST tạo được sticker từ ảnh trong máy trên mọi nền tảng ứng dụng đang hỗ trợ (web, Android, iOS, macOS, Windows, Linux) theo luồng: chọn ảnh → chọn vùng cắt → xác nhận.
- **FR-006**: Bước cắt ảnh MUST cho phép chọn một vùng chữ nhật tự do với tỉ lệ cạnh dài/cạnh ngắn không vượt 4:1. Vùng mặc định là vùng lớn nhất hợp lệ ở giữa ảnh. Không bắt buộc cắt vuông.
- **FR-007**: Ứng dụng MUST nhận mọi ảnh tĩnh mà thiết bị đọc được, tới 100 megapixel, và tự thu nhỏ trước khi tải lên để dữ liệu gửi lên máy chủ không vượt giới hạn của FR-014. Ảnh vượt 100 megapixel MUST bị từ chối ngay trên thiết bị với thông báo "Ảnh quá lớn".
- **FR-008**: Sticker sau xử lý MUST có cạnh dài tối đa 512 điểm ảnh, giữ tỉ lệ của vùng đã cắt, giữ đúng chiều xoay của ảnh gốc, và không phóng to ảnh nhỏ hơn.
- **FR-009**: Sticker có điểm ảnh trong suốt MUST được lưu ở định dạng giữ được độ trong suốt. Sticker không có điểm ảnh trong suốt MUST được lưu ở định dạng ảnh nén (dung lượng nhỏ hơn).
- **FR-010**: Mỗi sticker sau xử lý MUST không vượt 500KB. Nếu vượt, hệ thống MUST tự giảm kích thước cạnh dài tới khi vừa, không từ chối người dùng.
- **FR-011**: Sticker vừa tạo MUST xuất hiện ở đầu mục "Của tôi" ngay khi tạo xong, không cần tải lại bảng chọn. Trong lúc tải lên, người dùng MUST thấy trạng thái đang xử lý.
- **FR-012**: Tạo thất bại (mất mạng, máy chủ từ chối, quá thời gian chờ) MUST NOT để lại sticker hỏng trong bộ sưu tập, MUST NOT trừ lượt tạo trong ngày, và MUST hiện thông báo lỗi thân thiện cho biết người dùng cần làm gì.
- **FR-013**: Một yêu cầu tạo bị gửi lặp (cùng yêu cầu gửi lại do mạng) MUST chỉ tạo một sticker và chỉ trừ một lượt.

**Kiểm tra phía máy chủ và bảo vệ tài nguyên**

- **FR-014**: Máy chủ MUST tự kiểm mọi dữ liệu ảnh nhận được, không tin vào kiểm tra phía ứng dụng:
  - Định dạng thật theo nội dung file MUST là JPG, PNG hoặc WebP.
  - Dung lượng ≤ 5MB.
  - Kích thước ≤ 4096×4096 điểm ảnh, tỉ lệ ≤ 4:1.

  Dữ liệu sai MUST bị từ chối với thông báo nói rõ lý do.
- **FR-015**: Máy chủ MUST đọc kích thước khai báo của ảnh và từ chối ảnh vượt trần **trước khi** giải mã. Bộ nhớ dùng để giải mã một ảnh MUST bị chặn trên, không phụ thuộc kích thước ảnh khai báo (chống "bom ảnh").
- **FR-016**: Nếu ảnh nhận được lớn hơn chuẩn sticker (FR-008, FR-010), máy chủ MUST tự thu nhỏ thay vì từ chối.
- **FR-017**: Máy chủ MUST xử lý tối đa 2 ảnh sticker cùng lúc trên toàn hệ thống. Yêu cầu vượt mức MUST xếp hàng chờ. Yêu cầu chờ quá 30 giây MUST nhận lỗi "Máy chủ đang bận, vui lòng thử lại" và không bị trừ lượt.
- **FR-018**: Mỗi sticker MUST chỉ được xử lý ảnh một lần lúc tạo. Gửi, chuyển tiếp và hiển thị sticker MUST NOT phát sinh xử lý ảnh trên máy chủ.

**Giới hạn**

- **FR-019**: Một người dùng MUST NOT có quá 100 sticker đang có trong bộ sưu tập. Sticker đã xoá không tính vào con số này.
- **FR-020**: Một người dùng MUST NOT tạo quá 30 lượt mới mỗi ngày (ngày lịch theo múi giờ cấu hình, mặc định giờ Việt Nam). Tạo từ ảnh, "Lưu thành sticker" và khôi phục sticker đã xoá đều tính lượt. Xoá MUST NOT trả lại lượt.
- **FR-021**: Các giới hạn ở FR-019 và FR-020 MUST đúng cả khi nhiều thiết bị gửi yêu cầu đồng thời. Không được vượt trần do tranh chấp.
- **FR-022**: Khi chạm giới hạn, ứng dụng MUST báo trước khi người dùng mất công chọn ảnh hoặc cắt ảnh. Thông báo MUST nói rõ giới hạn nào và việc cần làm (xoá bớt, hoặc đợi tới ngày mai).
- **FR-023**: Mọi con số giới hạn MUST cấu hình được mà không sửa mã nguồn, để từng bản cài on-premise nới hoặc siết theo máy của mình:
  - 100 sticker đang có, 30 lượt mỗi ngày.
  - 5MB, 4096 điểm ảnh, 100 megapixel, tỉ lệ 4:1.
  - 512 điểm ảnh, 500KB.
  - 2 ảnh xử lý cùng lúc, 30 giây chờ.

**Lưu thành sticker từ cuộc trò chuyện**

- **FR-024**: Menu thao tác (chuột phải / nhấn giữ) của tin ảnh (kể cả từng ảnh trong cụm ảnh) và tin sticker cá nhân MUST có mục "Lưu thành sticker". Tin sticker hệ thống, video, tệp, GIF, tin đã thu hồi MUST NOT có mục này. Trình xem ảnh không có mục này ở bản đầu.
- **FR-025**: Lưu từ một tin sticker cá nhân MUST thêm sticker vào bộ sưu tập ngay, không qua bước cắt ảnh. Sticker mới MUST dùng chung file ảnh với sticker gốc, không tạo bản sao.
- **FR-026**: Lưu từ một tin ảnh MUST đưa người dùng tới bước cắt ảnh (FR-006) với chính ảnh đó, sau đó đi theo đúng luồng và giới hạn của tạo từ ảnh trong máy.
- **FR-027**: Khi lưu từ một tin sticker, máy chủ MUST chỉ cho lưu nếu người dùng đang có quyền xem tin đó: còn là thành viên cuộc trò chuyện, tin chưa thu hồi, chưa bị ẩn hoặc xoá lịch sử ở phía người đó. Lưu từ tin ảnh dùng chính ảnh mà ứng dụng đang hiển thị cho người dùng, rồi đi qua cùng luồng tạo từ ảnh trong máy (FR-026). Người dùng vốn đã lưu được ảnh đó về máy, nên máy chủ không kiểm nguồn thêm.
- **FR-028**: Lưu một sticker đã có trong bộ sưu tập MUST báo "Sticker đã có trong bộ sưu tập" và MUST NOT trừ lượt. Lưu hoặc tạo lại một sticker mình đã xoá MUST khôi phục sticker cũ lên đầu bộ sưu tập.

**Gửi sticker cá nhân**

- **FR-029**: Người dùng MUST gửi được sticker cá nhân của mình trong cuộc trò chuyện 1:1 và nhóm, theo cùng cách và cùng các thao tác đi kèm (trả lời, chuyển tiếp, thả cảm xúc, ghim, lưu, thu hồi, xoá ở phía tôi) như sticker hệ thống.
- **FR-030**: Máy chủ MUST từ chối khi một người gửi sticker cá nhân của người khác như một tin mới, hoặc gửi sticker đã bị xoá khỏi bộ sưu tập. Chuyển tiếp một tin có sẵn chứa sticker cá nhân của người khác MUST vẫn được phép.
- **FR-031**: Tin sticker cá nhân MUST hiển thị cho người nhận giống hệt sticker hệ thống (kích thước, không viền, không mở trình xem ảnh), realtime với cùng độ trễ như tin văn bản.
- **FR-032**: Sticker cá nhân vừa gửi MUST được đưa vào mục "Gần đây" như sticker hệ thống. Sticker đã xoá MUST bị gỡ khỏi "Gần đây" ở lần mở bảng chọn tiếp theo trên mọi thiết bị.

**Xoá sticker**

- **FR-033**: Người dùng MUST xoá được sticker khỏi "Của tôi" bằng nhấn giữ (mobile) hoặc chuột phải (desktop), qua một bước xác nhận.
- **FR-034**: Xoá một sticker đã từng được gửi trong ít nhất một tin nhắn MUST chỉ ẩn nó khỏi bộ sưu tập. Mọi tin đã gửi, ở mọi cuộc trò chuyện và mọi phía, MUST vẫn hiển thị đúng ảnh, kể cả trên thiết bị chưa từng lưu cache ảnh đó.
- **FR-035**: Xoá một sticker chưa từng được gửi MUST xoá hẳn sticker đó. File ảnh của nó MUST bị xoá khỏi kho ngay, trừ khi còn sticker khác (của bất kỳ ai) dùng chung file.
- **FR-036**: Xoá sticker của mình MUST NOT ảnh hưởng tới sticker mà người khác đã lưu từ nó.

**Lưu trữ, quyền xem và sao lưu**

- **FR-037**: Ảnh trùng nội dung MUST dùng chung một file trên kho lưu trữ, dù đến từ cùng hay khác người dùng.
- **FR-038**: Ảnh sticker cá nhân MUST nằm ở đường dẫn ngẫu nhiên không đoán được. Mọi người nhận tin MUST xem được mà không cần thao tác thêm.
- **FR-039**: File sticker cá nhân MUST nằm trong kho lưu trữ đang được sao lưu hằng đêm. Khôi phục từ một bản sao lưu MUST khôi phục được mọi sticker cá nhân tạo trước thời điểm sao lưu.
- **FR-040**: Mọi chuỗi giao diện mới MUST có đủ tiếng Việt và tiếng Anh như phần còn lại của ứng dụng.

### Key Entities *(include if feature involves data)*

- **Sticker cá nhân**: một mục trong bộ sưu tập của đúng một người dùng.
  - Có: chủ sở hữu, ảnh sticker nó dùng, thời điểm tạo hoặc khôi phục (để sắp xếp).
  - Trạng thái: đang có / đã xoá (ẩn), và đã từng được gửi hay chưa.
  - Tin nhắn tham chiếu sticker cá nhân theo mã, như sticker hệ thống.
- **Ảnh sticker**: file ảnh đã xử lý, định danh theo nội dung.
  - Có: kích thước, định dạng, dung lượng.
  - Nhiều sticker cá nhân (của một hay nhiều người) có thể dùng chung một ảnh. File chỉ bị xoá khi không còn sticker nào cần nó.
- **Lượt tạo trong ngày**: số lần tạo, lưu hoặc khôi phục sticker của một người trong một ngày lịch, dùng để áp giới hạn FR-020.
- **Tin nhắn sticker** (đã có từ feature 011): tham chiếu một sticker (hệ thống hoặc cá nhân) theo mã. Không lưu bản sao ảnh trong tin.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Người dùng tạo xong một sticker từ ảnh trong máy (từ lúc bấm "+" tới lúc sticker hiện trong "Của tôi") trong dưới 30 giây với mạng văn phòng bình thường, bằng không quá 4 thao tác.
- **SC-002**: "Lưu thành sticker" từ một sticker cá nhân của người khác cần không quá 2 thao tác, và sticker hiện trong "Của tôi" trong dưới 3 giây.
- **SC-003**: 100% tin sticker cá nhân đã gửi vẫn hiển thị đúng ảnh sau khi chủ sở hữu xoá sticker khỏi bộ sưu tập. Kiểm ở cả phía người gửi và người nhận, trên thiết bị có và không có cache.
- **SC-004**: Mỗi sticker lưu trữ không vượt 500KB. Với ảnh chụp không trong suốt, dung lượng trung bình dưới 150KB.
- **SC-005**: Lưu từ sticker của người khác và tải lên ảnh trùng nội dung không làm tăng số file trong kho (kiểm bằng đếm trước/sau).
- **SC-006**: Xoá một sticker chưa từng gửi (và không dùng chung) giảm đúng 1 file trong kho ngay sau thao tác xoá.
- **SC-007**: 100% ảnh "bom" (khai vượt trần kích thước), file giả ảnh và file vượt 5MB gửi thẳng lên máy chủ bị từ chối. Trong lúc xử lý chúng, bộ nhớ máy chủ tăng không quá 50MB.
- **SC-008**: Trên cấu hình on-premise 2GB RAM, khi 10 người tạo sticker cùng lúc, tin nhắn văn bản của những người khác vẫn tới người nhận trong vòng 1 giây và cuộc gọi đang diễn ra không bị gián đoạn.
- **SC-009**: Trong 100 lần gửi đồng thời vượt giới hạn (từ nhiều thiết bị), tổng số sticker không bao giờ vượt 100 và số lượt trong ngày không bao giờ vượt 30.
- **SC-010**: 100% lần một người cố gửi sticker cá nhân của người khác như tin mới bị từ chối, trong khi 100% lần chuyển tiếp tin chứa sticker đó thành công.
- **SC-011**: Sau khi khôi phục hệ thống từ bản sao lưu hằng đêm, 100% sticker cá nhân tạo trước thời điểm sao lưu hiển thị lại được trong bộ sưu tập và trong tin cũ.

## Assumptions

- Người dùng chủ yếu là nhân viên trong cùng tổ chức (khoảng 300 người trên bản cài lớn nhất). Không có kiểm duyệt nội dung sticker ở bản này; nội dung không phù hợp được xử lý như với ảnh thường (thu hồi, báo quản trị).
- Ngoài phạm vi bản đầu: sticker động (GIF), tách nền tự động, thêm chữ/vẽ lên sticker, nhiều bộ sticker cá nhân, đổi thứ tự sticker, chia sẻ cả bộ cho người khác, xoá nhiều sticker một lần, "Lưu thành sticker" trong trình xem ảnh.
- Không có dọn rác định kỳ cho file của sticker đã xoá nhưng từng được gửi. Dung lượng được chặn trần bởi FR-019 và FR-020 (ước tính trường hợp xấu nhất khoảng 4,5GB cho 300 người). Dọn rác sẽ cân nhắc khi số liệu thực tế cho thấy cần.
- Ảnh sticker cá nhân có cùng mức bảo vệ đường dẫn với avatar và sticker hệ thống hiện tại (đường dẫn ngẫu nhiên, không cần đăng nhập để tải ảnh). Người có được đường dẫn có thể xem ảnh.
- Mục "Gần đây" tiếp tục lưu trên từng thiết bị như feature 011. Chỉ việc gỡ sticker đã xoá là đối chiếu với máy chủ.
- Tái dùng: cơ chế tin nhắn sticker, hiển thị và fallback "Sticker không khả dụng" của feature 011; bảng chọn hợp nhất; luồng chuyển tiếp; bộ xử lý ảnh có chống bom ảnh của avatar (feature 015, kèm trần 100 megapixel); bản sao lưu hằng đêm của kho tệp.
- Bản sửa lỗi sao lưu (dọn bản sao theo tên thay vì mtime) đã có trước khi tính năng này lên production, để FR-039 kiểm chứng được.
