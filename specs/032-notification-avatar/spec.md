# Feature Specification: Ảnh đại diện trên thông báo tin nhắn

**Feature Branch**: `032-notification-avatar`

**Created**: 2026-08-05

**Status**: Draft

**Input**: User description: "Đính kèm ảnh đại diện (avatar) người gửi/nhóm vào push notification và local notification trên cả 4 nền tảng (Android, iOS, macOS, Windows), giống Zalo/Viber. Chat nhóm hiển thị avatar người gửi cụ thể (không phải avatar nhóm), tiêu đề vẫn là tên nhóm. Chat 1-1 hiển thị avatar người đang trò chuyện. Ảnh phải là bản thu nhỏ, có timeout/fallback để không làm chậm hoặc mất thông báo. macOS/Windows chỉ nhận thông báo khi ứng dụng đang chạy (kể cả ẩn) — giới hạn nền tảng đã biết, ngoài phạm vi feature này."

## Clarifications

### Session 2026-08-05

- Q: FR-007 yêu cầu ảnh đại diện mặc định "nhất quán với phần còn lại của ứng dụng" — trong khi UI hiện tại dùng kiểu "chữ cái đầu tên trên nền màu" (không phải ảnh tĩnh) khi không có avatar, rất khó tái tạo giống hệt trên cả 4 nền tảng notification. Trường hợp không có ảnh đại diện hợp lệ, thông báo nên hiển thị gì? → A: Dùng một icon/ảnh mặc định chung, đơn giản (ví dụ icon ứng dụng) cho mọi trường hợp không có avatar — không cố tái tạo kiểu "chữ cái đầu + màu nền" của UI.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Nhận diện người gửi qua avatar trên điện thoại (Priority: P1)

Người dùng dùng ứng dụng trên điện thoại (Android hoặc iOS). Khi có tin nhắn mới trong khi ứng dụng đang ở nền hoặc đã bị đóng hẳn, thông báo hiện lên trên màn hình kèm theo ảnh đại diện của người gửi, giúp người dùng biết ngay ai vừa nhắn tin mà không cần mở ứng dụng.

**Why this priority**: Đây là kịch bản phổ biến nhất — phần lớn thông báo tin nhắn được nhận khi ứng dụng không ở foreground trên di động. Giá trị nhận diện nhanh chỉ có ý nghĩa nếu hoạt động đúng ở đúng lúc app không chạy, kể cả bị hệ điều hành đóng hẳn.

**Independent Test**: Đóng hẳn ứng dụng, gửi một tin nhắn từ tài khoản khác tới người dùng, quan sát thông báo xuất hiện trên khay thông báo có kèm đúng ảnh đại diện của người gửi.

**Acceptance Scenarios**:

1. **Given** người dùng B đang trò chuyện 1-1 với người dùng A, ứng dụng của A đang đóng, **When** B gửi một tin nhắn, **Then** thông báo hiện trên máy A có ảnh đại diện của B kèm nội dung tin nhắn.
2. **Given** người dùng A là thành viên một nhóm chat, ứng dụng đang ở nền, **When** một thành viên C trong nhóm gửi tin nhắn, **Then** thông báo hiện trên máy A có tiêu đề là tên nhóm và ảnh đại diện là của C (không phải ảnh đại diện nhóm).
3. **Given** người gửi tin nhắn chưa từng đặt ảnh đại diện, **When** thông báo được tạo, **Then** thông báo hiển thị ảnh đại diện mặc định thay vì để trống hoặc lỗi hiển thị.

---

### User Story 2 - Nhận diện người gửi qua avatar trên máy tính (Priority: P2)

Người dùng dùng ứng dụng trên máy tính (Windows hoặc macOS), ứng dụng đang chạy nhưng cửa sổ bị thu nhỏ hoặc ẩn xuống khay hệ thống. Khi có tin nhắn mới, thông báo desktop hiện lên kèm ảnh đại diện của người gửi, giống trải nghiệm trên điện thoại.

**Why this priority**: Cải thiện trải nghiệm nhất quán giữa các nền tảng, nhưng tần suất sử dụng desktop trong lúc ứng dụng ở nền thấp hơn di động, và thông báo desktop chỉ khả dụng khi tiến trình ứng dụng còn sống nên phạm vi tác động hẹp hơn P1.

**Independent Test**: Thu nhỏ cửa sổ ứng dụng xuống khay hệ thống, gửi tin nhắn từ tài khoản khác, quan sát thông báo hệ điều hành hiện ra có kèm ảnh đại diện đúng người gửi.

**Acceptance Scenarios**:

1. **Given** ứng dụng macOS đang chạy nhưng cửa sổ bị ẩn, **When** nhận được tin nhắn mới, **Then** thông báo hệ thống hiện ra kèm ảnh đại diện người gửi.
2. **Given** ứng dụng Windows đang chạy trong khay hệ thống, **When** nhận được tin nhắn mới, **Then** toast thông báo hiện ra kèm ảnh đại diện người gửi.

---

### User Story 3 - Thông báo không bị trễ hoặc mất khi ảnh đại diện lỗi (Priority: P1)

Người dùng ở khu vực mạng chậm hoặc ảnh đại diện của người gửi tạm thời không truy cập được. Thông báo tin nhắn vẫn phải hiện ra đúng lúc với đầy đủ tiêu đề và nội dung — chỉ riêng ảnh đại diện được thay bằng ảnh mặc định nếu không tải kịp.

**Why this priority**: Đây là điều kiện an toàn bắt buộc — một tính năng trang trí (avatar) không được phép làm suy giảm chức năng cốt lõi (nhận thông báo đúng lúc, đầy đủ nội dung). Rủi ro nếu bỏ qua là nghiêm trọng (mất/trễ thông báo tin nhắn thật), nên xếp cùng mức ưu tiên với User Story 1.

**Independent Test**: Giả lập ảnh đại diện không tải được (URL lỗi hoặc mạng rất chậm), gửi tin nhắn, xác nhận thông báo vẫn hiện đúng thời điểm với tiêu đề/nội dung đầy đủ và ảnh đại diện mặc định.

**Acceptance Scenarios**:

1. **Given** ảnh đại diện của người gửi không thể tải được (lỗi mạng, URL hỏng), **When** tin nhắn được gửi, **Then** thông báo vẫn hiện đúng thời điểm với tiêu đề và nội dung đầy đủ, ảnh đại diện hiển thị mặc định.
2. **Given** ảnh đại diện của người gửi tải chậm hơn ngưỡng cho phép, **When** tin nhắn được gửi, **Then** thông báo không bị trì hoãn chờ ảnh — hiện đúng thời điểm với ảnh mặc định.

---

### Edge Cases

- Nhiều tin nhắn liên tiếp từ các người gửi khác nhau trong cùng một hội thoại khiến thông báo cũ bị thông báo mới ghi đè (gộp theo hội thoại): ảnh đại diện hiển thị phải là của người gửi tin nhắn **mới nhất**, không phải người gửi đầu tiên.
- Người dùng đổi ảnh đại diện sau khi thông báo cũ đã hiển thị: không yêu cầu cập nhật ngược ảnh trên thông báo đã hiện, chỉ ảnh hưởng thông báo phát sinh sau đó.
- Ứng dụng trên Windows/macOS bị thoát hẳn (không chạy nền): không nhận được thông báo nào (kể cả không có avatar) — đây là giới hạn nền tảng đã biết từ trước, ngoài phạm vi feature này.
- Người dùng tắt "xem trước nội dung" hoặc tắt hiển thị thông báo trong cài đặt: hành vi ẩn nội dung/tắt thông báo hiện có không thay đổi; khi thông báo vẫn được phép hiện, ảnh đại diện áp dụng theo đúng quy tắc trên.
- Thông báo không phải tin nhắn cá nhân (nhắc hẹn, mời vào nhóm, cuộc gọi, đồng bộ đọc): nằm ngoài phạm vi, xem mục Assumptions.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Hệ thống PHẢI hiển thị ảnh đại diện của người gửi trên thông báo tin nhắn mới ở Android và iOS, kể cả khi ứng dụng đang ở nền hoặc đã bị hệ điều hành đóng hẳn.
- **FR-002**: Hệ thống PHẢI hiển thị ảnh đại diện của người gửi trên thông báo tin nhắn mới ở Windows và macOS khi ứng dụng đang chạy (kể cả cửa sổ bị ẩn/thu nhỏ).
- **FR-003**: Trong hội thoại nhóm, ảnh đại diện hiển thị trên thông báo PHẢI là ảnh của người gửi tin nhắn cụ thể; tiêu đề thông báo vẫn hiển thị tên nhóm như hành vi hiện có.
- **FR-004**: Trong hội thoại 1-1, ảnh đại diện hiển thị trên thông báo PHẢI là ảnh của người đang gửi tin nhắn (phía bên kia cuộc trò chuyện).
- **FR-005**: Khi nhiều thông báo của cùng một hội thoại được gộp thành một thông báo (thông báo mới thay thế thông báo cũ), ảnh đại diện hiển thị PHẢI tương ứng với người gửi của tin nhắn mới nhất.
- **FR-006**: Nếu ảnh đại diện không tải được hoặc không tải xong trong thời gian cho phép, hệ thống PHẢI vẫn hiển thị thông báo đúng thời điểm với đầy đủ tiêu đề và nội dung — không được trì hoãn hay bỏ qua thông báo vì lý do tải ảnh.
- **FR-007**: Khi không có ảnh đại diện hợp lệ (người gửi chưa đặt ảnh, hoặc ảnh tải lỗi/timeout), thông báo PHẢI hiển thị một ảnh/icon mặc định chung (không cố tái tạo kiểu "chữ cái đầu + nền màu" hiện dùng trong UI ứng dụng) — giống nhau cho mọi trường hợp thiếu avatar, trên cả 4 nền tảng.
- **FR-008**: Ảnh đại diện hiển thị trên thông báo PHẢI dùng bản kích thước rút gọn, đủ để nhận diện người gửi, nhằm không làm tăng đáng kể thời gian xử lý và hiển thị thông báo.
- **FR-009**: Tính năng áp dụng cho thông báo tin nhắn cá nhân (DM và nhóm). Các loại thông báo khác của hệ thống (nhắc hẹn, mời vào nhóm, cuộc gọi, đồng bộ trạng thái đọc) không nằm trong phạm vi và tiếp tục hiển thị như hiện tại.

### Key Entities

- **Thông báo tin nhắn (Message Notification)**: Đại diện cho một cảnh báo hiển thị cho người dùng khi có tin nhắn mới; mang tiêu đề (tên người gửi hoặc tên nhóm), nội dung rút gọn, và giờ đây thêm ảnh đại diện của người gửi cụ thể.
- **Người gửi (Sender)**: Người tạo ra tin nhắn kích hoạt thông báo; có một ảnh đại diện (hoặc ảnh mặc định nếu chưa đặt) dùng để hiển thị trên thông báo.
- **Hội thoại (Conversation)**: Ngữ cảnh của tin nhắn — 1-1 (avatar hiển thị = avatar người kia) hoặc nhóm (avatar hiển thị = avatar người gửi cụ thể, tiêu đề = tên nhóm).

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Trong điều kiện mạng bình thường, ít nhất 95% thông báo tin nhắn mới trên Android/iOS/Windows/macOS hiển thị đúng ảnh đại diện của người gửi tương ứng.
- **SC-002**: 100% thông báo tin nhắn vẫn hiển thị đúng thời điểm và đầy đủ nội dung ngay cả khi ảnh đại diện không tải được — không có trường hợp thông báo bị mất hoặc trễ vì lý do tải ảnh.
- **SC-003**: Việc thêm ảnh đại diện không làm tăng thời gian từ lúc tin nhắn được gửi tới lúc thông báo hiển thị quá 3 giây so với hành vi hiện tại (không có avatar).
- **SC-004**: Người dùng trong hội thoại nhóm có thể phân biệt được người gửi tin nhắn chỉ bằng cách nhìn thông báo, không cần mở ứng dụng.

## Assumptions

- Phạm vi giới hạn ở thông báo tin nhắn cá nhân (loại "message", gồm DM và nhóm) — các loại thông báo khác của hệ thống (nhắc hẹn, mời vào nhóm, cuộc gọi, đồng bộ đọc) không nằm trong phạm vi tính năng này.
- Chỉ 4 nền tảng được nêu (Android, iOS, macOS, Windows) nằm trong phạm vi; Linux không được yêu cầu và không nằm trong phạm vi.
- Ngưỡng thời gian chờ tải ảnh đại diện trước khi coi là "quá lâu" (fallback về ảnh mặc định) do đội phát triển tự quyết định ở bước lập kế hoạch kỹ thuật, miễn đáp ứng SC-003.
- Trên Windows và macOS, thông báo (dù có avatar hay không) chỉ khả dụng khi tiến trình ứng dụng đang chạy (kể cả ẩn xuống khay hệ thống); khi người dùng thoát hẳn ứng dụng sẽ không nhận được thông báo nào — đây là giới hạn nền tảng đã tồn tại từ trước, không phải phạm vi cần giải quyết của tính năng này.
- Ảnh đại diện hiển thị trên thông báo dùng nguồn ảnh đại diện hiện có của người dùng trong hệ thống (không yêu cầu người dùng tải ảnh riêng cho mục đích thông báo).
