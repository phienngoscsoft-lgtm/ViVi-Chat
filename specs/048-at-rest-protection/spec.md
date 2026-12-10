# Feature Specification: Bảo vệ dữ liệu lưu trữ (theo hướng Slack)

**Feature Branch**: `048-at-rest-protection`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Bảo vệ dữ liệu lưu trữ theo hướng Slack: mã hoá bản sao lưu (Postgres + MinIO) với khoá do khách hàng giữ, mã hoá dữ liệu khi lưu, rà audit log cho thao tác nhạy cảm của admin, hướng dẫn phân quyền vận hành"

## Bối cảnh

Sản phẩm cài on-premise cho tổ chức. Thay vì mã hoá đầu cuối (hướng riêng, spec 047), spec này đi theo cách các
ứng dụng chat doanh nghiệp như Slack làm: **nhiều lớp bảo vệ quanh máy chủ**, giữ nguyên mọi tính năng đang có
(tìm kiếm, xem trước tài liệu, xuất dữ liệu, lưu giữ).

Hiện trạng (khảo sát ngày 2026-12-10):

- **Bản sao lưu ở dạng rõ.** Bản sao lưu cơ sở dữ liệu, kho tệp và gói cấu hình được ghi ra đĩa và đồng bộ sang
  máy/NAS/kho lưu trữ đám mây khác mà không mã hoá. Ai lấy được một bản sao lưu là đọc được toàn bộ tin nhắn,
  tệp đính kèm của mọi người.
- **Bí mật hệ thống nằm trong bản sao lưu.** Gói cấu hình chứa file biến môi trường (mật khẩu cơ sở dữ liệu, khoá
  ký phiên đăng nhập, khoá kho tệp…), file bản quyền và khoá dịch vụ thông báo đẩy — cũng ở dạng rõ, cũng được
  đẩy ra ngoài. Lộ gói này là kẻ xấu giả mạo được phiên đăng nhập của bất kỳ ai.
- **Kho tệp lưu dạng rõ trên đĩa máy chủ.** Ai sao chép được ổ đĩa là đọc được tệp.
- **Audit log còn sót thao tác nhạy cảm của quản trị viên**: xem nhật ký kiểm toán và phát hành bản cập nhật
  ứng dụng chưa được ghi lại.
- **Chưa có hướng dẫn phân quyền vận hành**: ai được vào máy chủ, ai giữ khoá, ai được truy cập trực tiếp cơ sở
  dữ liệu.

## Clarifications

### Session 2026-12-10

- Q: Bước kiểm tra bảo vệ chạy ở đâu? → A: Công cụ dòng lệnh cho người vận hành trên máy chủ (chạy riêng và tự chạy cuối bước thiết lập sao lưu); không có màn hình trong ứng dụng.
- Q: Ghi nhật ký việc xem nhật ký kiểm toán ở mức nào? → A: Mỗi lần truy vấn (mở, lọc, tìm, sang trang) là một dòng, kèm tóm tắt bộ lọc; không gộp.
- Q: "Lần thử thao tác quản trị bị từ chối" gồm những gì? → A: Người dùng đã đăng nhập nhưng không phải quản trị viên đang hoạt động gọi bất kỳ thao tác quản trị nào (bị từ chối 403); thiếu/sai token (401) không tính.
- Q: Mã hoá kho tệp bật mặc định khi nào? → A: Bản cài mới bật sẵn (bộ cài tự tạo khoá); bản cài nâng cấp giữ tắt cho tới khi người vận hành bật và chạy công cụ chuyển đổi, trong lúc đó kiểm tra bảo vệ báo Chưa đạt.
- Q: Phần khoá giải mã bản sao lưu có bắt buộc đặt mật khẩu không? → A: Bắt buộc khi tạo khoá bằng công cụ thiết lập (người giữ khoá nhập mật khẩu); công cụ không xuất phần khoá giải mã dạng không mật khẩu.

## User Scenarios & Testing *(mandatory)*

Tác nhân chính:

- **Người vận hành** (IT của tổ chức khách hàng): cài đặt, sao lưu, khôi phục, vận hành máy chủ.
- **Người giữ khoá** (thường là trưởng IT hoặc người được ban lãnh đạo chỉ định): cất giữ khoá giải mã bản sao
  lưu ngoài máy chủ.
- **Quản trị viên ứng dụng**: quản lý người dùng trong app; thao tác của họ phải được ghi lại.
- **Người kiểm tra/kiểm toán**: đọc nhật ký kiểm toán để biết ai đã làm gì.

### User Story 1 - Bản sao lưu được mã hoá, chỉ người giữ khoá mở được (Priority: P1)

Mỗi lần sao lưu, toàn bộ bản sao lưu (cơ sở dữ liệu, kho tệp, cấu hình và bí mật) được mã hoá trước khi ghi ra
đĩa và trước khi đồng bộ ra ngoài. Ai lấy được bản sao lưu mà không có khoá thì không đọc được gì.

**Why this priority**: Đây là lỗ hổng thực tế và dễ xảy ra nhất hiện nay (mất NAS, lộ tài khoản lưu trữ đám mây,
sao chép nhầm thư mục). Vá nó cho lợi ích lớn nhất với công sức nhỏ nhất.

**Independent Test**: Gửi một tin chứa chuỗi đánh dấu và tải lên một tệp chứa chuỗi đánh dấu → chạy sao lưu →
quét toàn bộ thư mục sao lưu và đích đồng bộ: không thấy chuỗi đánh dấu, không thấy giá trị bí mật nào của file
biến môi trường.

**Acceptance Scenarios**:

1. **Given** hệ thống đã cấu hình khoá sao lưu, **When** lịch sao lưu chạy, **Then** mọi thành phần của bản sao
   lưu (dữ liệu, tệp, cấu hình, gói mang đi) chỉ tồn tại ở dạng đã mã hoá trong thư mục sao lưu.
2. **Given** bản sao lưu đã mã hoá, **When** đồng bộ sang máy/NAS/kho đám mây khác, **Then** chỉ bản đã mã hoá rời
   khỏi máy chủ.
3. **Given** quá trình mã hoá thất bại giữa chừng (hết đĩa, lỗi khoá), **When** sao lưu kết thúc, **Then** không còn
   phần dữ liệu dạng rõ nào nằm lại trên đĩa, lần sao lưu đó được đánh dấu thất bại và người vận hành nhận cảnh
   báo qua kênh cảnh báo đã cấu hình.
4. **Given** kẻ xấu có toàn quyền trên máy chủ đang chạy nhưng không có khoá của người giữ khoá, **When** họ lấy
   các bản sao lưu cũ, **Then** họ không giải mã được, vì máy chủ chỉ giữ phần khoá dùng để mã hoá; phần khoá để
   giải mã do người giữ khoá cất ngoài máy chủ.
5. **Given** bản cài đang chạy được nâng cấp lên phiên bản có tính năng này nhưng chưa cấu hình khoá, **When** lịch
   sao lưu chạy, **Then** vẫn sao lưu dạng rõ như trước, gửi cảnh báo "bản sao lưu chưa được mã hoá" mỗi lần chạy,
   và bước kiểm tra bảo vệ báo Chưa đạt.
6. **Given** cài đặt mới, **When** chạy bước thiết lập sao lưu, **Then** bắt buộc tạo khoá sao lưu và người vận hành
   phải xác nhận đã cất phần khoá giải mã ra ngoài máy chủ trước khi hoàn tất.

---

### User Story 2 - Khôi phục và diễn tập khôi phục bằng khoá (Priority: P1)

Khi cần khôi phục (máy chủ hỏng, chuyển máy chủ mới), người vận hành cùng người giữ khoá dùng khoá để giải mã và
khôi phục. Hệ thống cho phép diễn tập khôi phục định kỳ để chắc chắn khoá và bản sao lưu dùng được.

**Why this priority**: Bản sao lưu mã hoá mà không khôi phục được thì còn tệ hơn không mã hoá. P1 đi cùng Story 1.

**Independent Test**: Lấy một bản sao lưu đã mã hoá, dựng lại trên máy chủ trống bằng khoá → đăng nhập được, thấy
đủ tin nhắn và tệp; thử với khoá sai → khôi phục từ chối, không làm hỏng dữ liệu đang có.

**Acceptance Scenarios**:

1. **Given** bản sao lưu đã mã hoá và khoá đúng, **When** người vận hành chạy khôi phục, **Then** hệ thống được
   dựng lại đầy đủ: người dùng đăng nhập được, tin nhắn, tệp đính kèm, cấu hình như tại thời điểm sao lưu.
2. **Given** khoá sai hoặc thiếu, **When** chạy khôi phục, **Then** quá trình dừng ngay trước khi đụng tới dữ liệu
   đang có, kèm thông báo rõ ràng "khoá không mở được bản sao lưu này".
3. **Given** bản sao lưu bị sửa đổi hoặc hỏng một phần, **When** chạy khôi phục, **Then** hệ thống phát hiện và từ
   chối khôi phục bản đó, không khôi phục dữ liệu sai lệch.
4. **Given** người vận hành chạy diễn tập khôi phục, **When** diễn tập xong, **Then** hệ thống báo kết quả (thành
   công/thất bại, thời gian, dung lượng) mà không ảnh hưởng tới hệ thống đang chạy.
5. **Given** bản sao lưu cũ dạng rõ (tạo trước khi có tính năng này), **When** chạy khôi phục, **Then** vẫn khôi
   phục được như hiện nay, kèm cảnh báo bản sao lưu này không được mã hoá.

---

### User Story 3 - Thay khoá sao lưu (Priority: P2)

Khi người giữ khoá nghỉ việc hoặc nghi khoá bị lộ, người vận hành thay khoá mới. Các bản sao lưu từ thời điểm đó
dùng khoá mới; các bản cũ vẫn khôi phục được bằng khoá cũ cho tới khi hết hạn lưu giữ.

**Why this priority**: Cần cho vận hành lâu dài, nhưng không chặn việc bảo vệ ban đầu.

**Independent Test**: Thay khoá → chạy sao lưu → bản mới chỉ mở được bằng khoá mới; bản trước đó vẫn mở được bằng
khoá cũ.

**Acceptance Scenarios**:

1. **Given** đang dùng khoá A, **When** người vận hành thay sang khoá B, **Then** mọi bản sao lưu sau đó mở được
   bằng B và không mở được bằng A.
2. **Given** đã thay sang khoá B, **When** khôi phục một bản sao lưu tạo trước đó, **Then** dùng khoá A vẫn mở được.
3. **Given** việc thay khoá, **When** hoàn tất, **Then** sự kiện thay khoá được ghi vào nhật ký vận hành (không ghi
   nội dung khoá).

---

### User Story 4 - Kho tệp được mã hoá khi lưu trên đĩa (Priority: P2)

Tệp đính kèm, ảnh đại diện và tài liệu cá nhân lưu trên đĩa máy chủ ở dạng đã mã hoá. Người dùng không thấy khác
biệt gì: tải lên, xem, tải về như cũ.

**Why this priority**: Bảo vệ khi ổ đĩa hoặc bản chụp đĩa (snapshot của nhà cung cấp VPS) bị sao chép. Ít xảy ra
hơn lộ bản sao lưu nên xếp sau P1.

**Independent Test**: Tải lên tệp chứa chuỗi đánh dấu → đọc trực tiếp thư mục dữ liệu kho tệp trên đĩa không thấy
chuỗi đó; người nhận vẫn tải về và mở được tệp.

**Acceptance Scenarios**:

1. **Given** tính năng đã bật, **When** người dùng tải lên tệp mới, **Then** tệp nằm trên đĩa ở dạng đã mã hoá và
   người có quyền vẫn xem/tải bình thường.
2. **Given** hệ thống đang có sẵn tệp dạng rõ từ trước, **When** người vận hành chạy công cụ chuyển đổi, **Then**
   các tệp cũ được mã hoá dần mà không gián đoạn dịch vụ; tiến độ được báo cáo.
3. **Given** tính năng đã bật, **When** đo thời gian tải lên/tải về, **Then** người dùng không cảm nhận được chậm đi
   (xem SC-005).

---

### User Story 5 - Nhật ký kiểm toán ghi đủ thao tác nhạy cảm của quản trị viên (Priority: P2)

Mọi thao tác nhạy cảm của quản trị viên ứng dụng đều được ghi vào nhật ký kiểm toán, kể cả việc xem chính nhật
ký kiểm toán và phát hành bản cập nhật ứng dụng.

**Why this priority**: "Không ngăn được hết thì ít nhất không ai lén lút được" — đây là lớp bảo vệ thay thế cho
mã hoá đầu cuối trước người có quyền. Phần lớn đã có (feature 042); spec này lấp chỗ sót.

**Independent Test**: Quản trị viên lần lượt thực hiện từng thao tác trong danh sách FR-017 và FR-018 → mỗi thao tác xuất hiện
đúng một dòng trong nhật ký kiểm toán với người thực hiện, thời điểm, đối tượng.

**Acceptance Scenarios**:

1. **Given** quản trị viên mở xem nhật ký kiểm toán (kể cả lọc/tìm), **When** xem xong, **Then** có một dòng ghi lại
   ai đã xem, lúc nào, với bộ lọc gì.
2. **Given** quản trị viên phát hành một bản cập nhật ứng dụng, **When** phát hành, **Then** nhật ký ghi người phát
   hành, phiên bản, nền tảng và đường tải tệp cài đặt đã công bố.
3. **Given** một thao tác nhạy cảm bị từ chối (không đủ quyền), **When** xảy ra, **Then** nhật ký ghi lần thử thất
   bại đó.
4. **Given** bất kỳ dòng nhật ký nào, **When** đọc, **Then** không chứa mật khẩu, mã thông báo, khoá hay nội dung tin
   nhắn.
5. **Given** quản trị viên ứng dụng, **When** cố sửa hoặc xoá dòng nhật ký kiểm toán qua ứng dụng, **Then** không có
   cách nào làm được; nhật ký chỉ bị dọn theo chính sách lưu giữ đã cấu hình.

---

### User Story 6 - Hướng dẫn phân quyền vận hành và kiểm tra khi cài đặt (Priority: P3)

Người vận hành có một tài liệu và một bước kiểm tra tự động khi cài đặt, cho biết hệ thống đã đạt các mức bảo
vệ khuyến nghị chưa: ổ đĩa được mã hoá chưa, khoá sao lưu cất đúng chỗ chưa, các cổng quản trị có lộ ra ngoài
không, bí mật mặc định đã được đổi chưa.

**Why this priority**: Phần lớn là tài liệu và quy trình; giá trị cao nhưng không chặn các phần trên.

**Independent Test**: Chạy bước kiểm tra trên một bản cài mới chưa cấu hình gì → báo đúng các mục chưa đạt; cấu
hình đúng khuyến nghị → tất cả đạt.

**Acceptance Scenarios**:

1. **Given** bản cài đặt mới, **When** chạy kiểm tra bảo vệ, **Then** nhận danh sách từng mục với trạng thái
   Đạt/Chưa đạt và hướng dẫn khắc phục cho mục chưa đạt.
2. **Given** ổ đĩa chứa dữ liệu chưa được mã hoá ở mức hệ điều hành, **When** chạy kiểm tra, **Then** mục "Mã hoá ổ
   đĩa" báo Chưa đạt kèm hướng dẫn.
3. **Given** còn dùng bí mật mặc định/mẫu ở file biến môi trường, **When** chạy kiểm tra, **Then** báo Chưa đạt.
4. **Given** tài liệu phân quyền vận hành, **When** người vận hành đọc, **Then** biết rõ: vai trò nào được vào máy
   chủ, được truy cập trực tiếp cơ sở dữ liệu/kho tệp, ai giữ khoá sao lưu, quy trình thay khoá, quy trình khi
   người giữ quyền nghỉ việc.

---

### Edge Cases

- **Mất khoá giải mã bản sao lưu**: các bản sao lưu đó không khôi phục được — không có cửa hậu. Hướng dẫn cài đặt
  bắt buộc người vận hành xác nhận đã cất khoá ở ít nhất hai nơi tách biệt, ngoài máy chủ.
- **Đĩa đầy khi đang mã hoá**: không để lại dữ liệu dạng rõ dang dở; báo thất bại và cảnh báo.
- **Bản sao lưu dạng rõ cũ còn trên đĩa và ở đích đồng bộ** sau khi bật mã hoá: được báo cho người vận hành, kèm
  lựa chọn xoá hoặc mã hoá lại; không tự xoá khi chưa được xác nhận.
- **Khôi phục sang máy chủ hoàn toàn mới**: chỉ cần bản sao lưu đã mã hoá + khoá là đủ dựng lại, không phụ thuộc
  máy chủ cũ.
- **Hai lần sao lưu chạy chồng nhau**: lần sau chờ hoặc bỏ qua, không làm hỏng bản của lần trước.
- **Khoá sao lưu cấu hình sai định dạng**: phát hiện ngay khi cấu hình hoặc ở lần chạy đầu, trước khi ghi bất kỳ
  dữ liệu nào.
- **Đồng bộ ra ngoài thất bại**: bản đã mã hoá vẫn nằm lại trên máy chủ; cảnh báo; lần sau đồng bộ tiếp.
- **Chuyển đổi kho tệp cũ bị gián đoạn** (khởi động lại máy chủ): chạy lại tiếp từ chỗ dừng, không mã hoá hai lần,
  không mất tệp.
- **Nhật ký kiểm toán bị dọn theo chính sách lưu giữ**: chính việc dọn được ghi lại (số dòng, khoảng thời gian),
  như hiện nay.

## Requirements *(mandatory)*

### Functional Requirements

**Mã hoá bản sao lưu**

- **FR-001**: Mọi thành phần của bản sao lưu — cơ sở dữ liệu, kho tệp, gói cấu hình (gồm file biến môi trường,
  bản quyền, khoá dịch vụ đẩy), gói mang đi — MUST được mã hoá trước khi ghi xong ra thư mục sao lưu.
- **FR-002**: Chỉ bản đã mã hoá MUST được đồng bộ ra đích ngoài máy chủ (máy/NAS khác, kho đám mây).
- **FR-003**: Khoá sao lưu MUST là cặp khoá tách đôi: máy chủ chỉ giữ phần dùng để **mã hoá**; phần dùng để **giải
  mã** do người giữ khoá cất ngoài máy chủ và MUST NOT nằm trên máy chủ (kể cả trong gói cấu hình được sao lưu) ngoài
  lúc đang khôi phục/diễn tập. Phần giải mã MUST được bảo vệ thêm bằng mật khẩu do người giữ khoá đặt khi tạo khoá.
- **FR-004**: Khi mã hoá thất bại, hệ thống MUST xoá mọi phần dạng rõ tạm thời của lần sao lưu đó, đánh dấu lần đó
  thất bại và gửi cảnh báo qua kênh cảnh báo đã cấu hình (email/webhook hiện có).
- **FR-005**: Khi chưa cấu hình khoá (bản cài nâng cấp), sao lưu MUST vẫn chạy ở dạng rõ như hiện nay, kèm cảnh báo
  mỗi lần chạy qua kênh cảnh báo đã cấu hình. Bước thiết lập sao lưu cho bản cài mới MUST bắt buộc tạo khoá và yêu cầu
  người vận hành xác nhận đã cất phần khoá giải mã ra ngoài máy chủ.
- **FR-006**: Bản sao lưu MUST có cơ chế phát hiện bị sửa đổi/hỏng; khôi phục MUST từ chối bản không toàn vẹn.
- **FR-007**: Mã hoá MUST giữ được cơ chế sao lưu tăng dần hiện có của kho tệp — mỗi lần sao lưu không được phải
  sao chép lại toàn bộ kho tệp chỉ vì đã mã hoá.
- **FR-008**: Khoá, mật khẩu và giá trị bí mật MUST NOT xuất hiện trong log, đầu ra màn hình hay cảnh báo.

**Khôi phục**

- **FR-009**: Công cụ khôi phục MUST giải mã và dựng lại hệ thống từ bản sao lưu đã mã hoá khi có khoá đúng.
- **FR-010**: Khôi phục MUST kiểm tra khoá và tính toàn vẹn **trước** khi thay đổi bất kỳ dữ liệu đang có nào.
- **FR-011**: Công cụ khôi phục MUST vẫn khôi phục được bản sao lưu dạng rõ tạo trước tính năng này, kèm cảnh báo.
- **FR-012**: Diễn tập khôi phục có hai mức:
  - **Tự động hằng ngày** (không cần khoá giải mã): kiểm tra bản sao lưu mới nhất đầy đủ thành phần và toàn vẹn.
  - **Diễn tập đầy đủ** (người giữ khoá mang khoá tới): giải mã và dựng lại trên môi trường tách biệt, không ảnh hưởng
    hệ thống đang chạy, báo cáo kết quả; phần khoá giải mã bị xoá khỏi máy chủ ngay khi diễn tập xong.

**Thay khoá**

- **FR-013**: Người vận hành MUST thay được khoá sao lưu; bản sao lưu mới dùng khoá mới, bản cũ vẫn mở được bằng
  khoá cũ; sự kiện thay khoá được ghi lại không kèm nội dung khoá.

**Mã hoá kho tệp khi lưu**

- **FR-014**: Tệp do người dùng tải lên (đính kèm, ảnh đại diện, sticker cá nhân, tài liệu cá nhân) MUST được lưu
  trên đĩa máy chủ ở dạng đã mã hoá; việc xem, tải, xem trước tài liệu, xuất dữ liệu, xoá dữ liệu hoạt động như cũ.
  Bản cài mới MUST bật sẵn; bản cài nâng cấp giữ tắt cho tới khi người vận hành bật.
- **FR-015**: Hệ thống MUST có công cụ chuyển đổi các tệp dạng rõ có sẵn sang dạng mã hoá, chạy nền, tiếp tục được
  sau gián đoạn, báo tiến độ.
- **FR-016**: Khoá mã hoá kho tệp MUST nằm ngoài thư mục dữ liệu kho tệp và MUST được đưa vào bản sao lưu cấu hình
  (đã mã hoá theo FR-001), để khôi phục đầy đủ được.

**Nhật ký kiểm toán**

- **FR-017**: Nhật ký kiểm toán MUST ghi thêm các thao tác: quản trị viên xem/tìm/lọc nhật ký kiểm toán (mỗi lần
  truy vấn một dòng, kèm tóm tắt bộ lọc); quản trị viên phát hành bản cập nhật ứng dụng (người, phiên bản, nền tảng,
  đường tải tệp cài đặt đã công bố); mọi lần người dùng đã đăng nhập nhưng không phải quản trị viên đang hoạt động thử thao tác
  quản trị và bị từ chối (yêu cầu thiếu/sai đăng nhập không tính).
- **FR-018**: Mọi thao tác quản trị viên tác động lên tài khoản hoặc dữ liệu của người khác MUST có dòng nhật ký.
  Danh sách đã có (tạo/sửa/khoá/mở khoá người dùng, đổi vai trò, đặt lại mật khẩu, đặt lại xác thực 2 lớp, xuất/xoá
  dữ liệu) được giữ nguyên; spec này rà lại để không còn thao tác nào sót.
- **FR-019**: Dòng nhật ký MUST NOT chứa mật khẩu, mã thông báo, khoá hay nội dung tin nhắn.
- **FR-020**: Ứng dụng MUST NOT có đường nào để sửa hoặc xoá dòng nhật ký kiểm toán ngoài chính sách lưu giữ tự động.

**Hướng dẫn & kiểm tra vận hành**

- **FR-021**: Hệ thống MUST có bước kiểm tra bảo vệ dạng công cụ dòng lệnh trên máy chủ, chạy được lúc cài đặt và
  bất kỳ lúc nào sau đó, báo Đạt/Chưa đạt
  cho từng mục: khoá sao lưu đã cấu hình; bản sao lưu gần nhất đã mã hoá và thành công; đích đồng bộ ngoài máy chủ đã
  cấu hình; ổ đĩa dữ liệu được mã hoá ở mức hệ điều hành; kho tệp mã hoá khi lưu; không còn bí mật mặc định/mẫu;
  cổng quản trị cơ sở dữ liệu/kho tệp không mở ra mạng ngoài; diễn tập khôi phục gần nhất không quá 90 ngày.
- **FR-022**: Tài liệu vận hành MUST mô tả: các vai trò vận hành và quyền của từng vai trò; ai giữ khoá sao lưu và
  cách cất giữ (ít nhất hai nơi tách biệt, ngoài máy chủ); quy trình thay khoá; quy trình khi người giữ quyền nghỉ
  việc; quy trình diễn tập khôi phục; cách mã hoá ổ đĩa khi cài máy chủ mới.

### Key Entities *(include if feature involves data)*

- **Bản sao lưu (Backup set)**: kết quả một lần sao lưu, gồm các thành phần cơ sở dữ liệu, kho tệp, cấu hình; có
  thời điểm tạo, trạng thái (thành công/thất bại), cờ đã mã hoá, nhận dạng khoá đã dùng, dấu toàn vẹn.
- **Khoá sao lưu (Backup key)**: khoá dùng để mã hoá/giải mã bản sao lưu; có nhận dạng (không lộ nội dung khoá) để
  biết bản sao lưu nào cần khoá nào; có thể có nhiều thế hệ sau khi thay khoá.
- **Khoá mã hoá kho tệp**: khoá dùng để mã hoá tệp khi lưu trên đĩa máy chủ.
- **Sự kiện kiểm toán**: đã có (feature 042); bổ sung các loại thao tác ở FR-017.
- **Kết quả kiểm tra bảo vệ**: danh sách mục kiểm tra, trạng thái, thời điểm chạy, hướng dẫn khắc phục.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% thành phần của bản sao lưu và mọi thứ ở đích đồng bộ không chứa chuỗi đánh dấu nào từ tin nhắn,
  tệp và file biến môi trường mẫu (quét toàn bộ sau khi sao lưu).
- **SC-002**: Khôi phục một bản sao lưu đã mã hoá lên máy chủ trống thành công 100% trong các lần diễn tập; thời gian
  khôi phục không tăng quá 25% so với khôi phục bản dạng rõ cùng kích thước.
- **SC-003**: Thời gian một lần sao lưu hằng ngày không tăng quá 25% so với hiện tại; dung lượng đĩa cho bản sao lưu
  kho tệp không tăng quá 10% (cơ chế tăng dần vẫn hoạt động).
- **SC-004**: 100% lần khôi phục với khoá sai hoặc bản sao lưu bị sửa bị từ chối trước khi chạm vào dữ liệu đang có.
- **SC-005**: Người dùng không cảm nhận được chậm đi: thời gian tải lên/tải về tệp 10 MB tăng không quá 10% sau khi bật
  mã hoá kho tệp.
- **SC-006**: 100% thao tác trong danh sách FR-017 và FR-018 xuất hiện trong nhật ký kiểm toán trong vòng 1 phút.
- **SC-007**: Người vận hành chưa từng làm có thể cấu hình khoá sao lưu, chạy sao lưu và diễn tập khôi phục thành công
  chỉ bằng tài liệu, trong vòng 30 phút.
- **SC-008**: Bước kiểm tra bảo vệ phát hiện đúng 100% các mục chưa đạt trên một bản cài cố tình cấu hình sai.

## Assumptions

- Sản phẩm triển khai theo bộ cài on-premise hiện có (máy chủ đơn, chạy bằng container), sao lưu theo lịch đặt sẵn
  như hiện nay; spec này nâng cấp cơ chế đó, không thay bằng cơ chế mới.
- Mã hoá ổ đĩa ở mức hệ điều hành (cho cơ sở dữ liệu và toàn bộ dữ liệu máy chủ) là trách nhiệm của người vận hành
  khi dựng máy chủ; sản phẩm cung cấp hướng dẫn và bước kiểm tra, không tự mã hoá ổ đĩa đang chạy.
- Mã hoá cơ sở dữ liệu ở mức từng cột/từng bảng không thuộc phạm vi: ổ đĩa mã hoá + bản sao lưu mã hoá đã che phần
  lớn rủi ro, và mã hoá theo cột sẽ phá tìm kiếm toàn văn.
- Khi máy chủ đang chạy bị chiếm toàn quyền, kẻ tấn công đọc được dữ liệu hiện hành — spec này không bảo vệ trường
  hợp đó (đó là phạm vi của mã hoá đầu cuối, spec 047). Spec này bảo vệ: bản sao lưu, ổ đĩa/bản chụp đĩa, tài khoản
  lưu trữ ngoài, và tạo dấu vết cho thao tác quản trị.
- Kênh cảnh báo (email/webhook) và cơ chế diễn tập khôi phục hiện có được dùng lại.
- Chính sách lưu giữ bản sao lưu (số ngày) giữ nguyên cách cấu hình hiện tại.
- Dùng thuật toán và công cụ mã hoá phổ biến, đã được kiểm chứng; không tự thiết kế thuật toán.

## Ngoài phạm vi

- Mã hoá đầu cuối tin nhắn (spec 047, nhánh riêng).
- Tích hợp hệ thống quản lý khoá chuyên dụng của khách hàng (HSM/KMS) — có thể làm sau nếu khách hàng yêu cầu.
- Đẩy nhật ký kiểm toán ra hệ thống giám sát tập trung bên ngoài (syslog/SIEM).
- Chống rò rỉ dữ liệu (DLP), rào chắn thông tin giữa các nhóm.
- Mã hoá cơ sở dữ liệu theo từng cột.
- Ghi lại truy cập trực tiếp vào cơ sở dữ liệu/máy chủ (ngoài ứng dụng) — chỉ giải quyết bằng hướng dẫn phân quyền
  (FR-022).
