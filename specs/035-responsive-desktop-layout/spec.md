# Feature Specification: Bố cục co giãn kiểu Zalo PC khi thu nhỏ cửa sổ desktop

**Feature Branch**: `035-responsive-desktop-layout`

**Created**: 2026-09-15

**Status**: Draft

**Input**: User description: "Responsive desktop layout kiểu Zalo PC khi thu nhỏ cửa sổ (web/macOS/Windows/Linux). Tách 2 trục: (1) độ rộng quyết định số cột — rộng: nav rail + danh sách + chat + panel thông tin/tìm kiếm cạnh nhau; trung bình: nav + danh sách + chat, panel thông tin/tìm kiếm thành ngăn kéo phủ từ phải có scrim (bấm scrim để đóng), không phủ nav rail; hẹp: nav rail + một khung (danh sách HOẶC chat, master-detail có nút back, giữ hội thoại đang mở khi kéo rộng lại). (2) cách tương tác (hover action, bôi đen chữ, context menu, dialog thay bottom sheet, toolbar composer desktop, tooltip) theo nền tảng/thiết bị nhập chứ không theo độ rộng — cửa sổ desktop hẹp KHÔNG bị coi là mobile. Điện thoại (Android/iOS) giữ nguyên UI mobile hiện tại. Hiện trạng: core/layout/responsive.dart có 1 breakpoint 900 (isWideLayout) dùng ~20 chỗ vừa để chia cột vừa làm cờ mobile; chat_shell.dart ẩn nav rail dưới 900 và ẩn info panel dưới 1024. Chỉ frontend."

## Bối cảnh

Người dùng bản máy tính (macOS, Windows, Linux, trình duyệt trên máy tính) hay thu nhỏ cửa sổ app để đặt cạnh ứng dụng khác. Hôm nay, khi cửa sổ hẹp hơn một ngưỡng, app **biến hẳn thành giao diện điện thoại**: mất cột điều hướng bên trái, mất nút hành động khi rê chuột lên tin nhắn, không bôi đen được chữ, menu bật lên từ đáy màn hình như trên điện thoại. Panel thông tin hội thoại thì biến mất hoàn toàn khi cửa sổ chưa đủ rộng.

Zalo PC xử lý khác: thu hẹp cửa sổ chỉ làm **giảm số cột** (4 → 3 → 1 khung), còn **cách thao tác vẫn là máy tính** — vẫn rê chuột, vẫn bôi đen chữ, vẫn có cột điều hướng. Panel thông tin khi thiếu chỗ thì trượt vào phủ lên khung chat thay vì biến mất.

Mục tiêu: người dùng máy tính thu nhỏ cửa sổ tới đâu cũng thao tác quen tay như cửa sổ lớn, chỉ bố cục tự sắp lại cho vừa.

## Clarifications

### Session 2026-09-15

- Q: Máy tính bảng (iPad, tablet Android) theo luật nào? → A: Giữ nguyên hành vi hiện tại của Android/iOS (kể cả tablet) — tính năng này chỉ đổi hành vi trên máy tính (macOS, Windows, Linux, và trình duyệt chạy trên các hệ đó). Tránh làm đổi UI đang dùng ổn trên thiết bị cảm ứng (FR-013).
- Q: Web mở trên trình duyệt điện thoại thì sao? → A: Coi như điện thoại — giữ UI mobile như hôm nay; nhận biết theo hệ điều hành mà trình duyệt báo (FR-013).
- Q: Ở chế độ hẹp, panel thông tin/tìm kiếm hiện thế nào? → A: Như chế độ trung bình — ngăn kéo phủ từ phải lên khung chat, không mở màn hình riêng (FR-008).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Cửa sổ hẹp vẫn thao tác kiểu máy tính (Priority: P1)

Người dùng macOS kéo cửa sổ app nhỏ lại còn khoảng 600px để đặt cạnh trình duyệt. Cột điều hướng vẫn ở bên trái. Rê chuột lên một tin nhắn vẫn hiện nút trả lời/chuyển tiếp/⋯ với tooltip; kéo chuột bôi đen được chữ trong tin; chuột phải mở menu ngữ cảnh; các menu và hộp chọn vẫn là hộp thoại/popup kiểu máy tính chứ không phải tấm trượt từ đáy lên. Thanh công cụ soạn tin giữ kiểu máy tính.

**Why this priority**: Đây là lỗi trải nghiệm lớn nhất hôm nay — thu nhỏ cửa sổ làm mất hàng loạt thao tác quen thuộc. Chỉ riêng việc này đã giải quyết phần lớn phàn nàn.

**Independent Test**: Trên macOS/Windows/web máy tính, thu cửa sổ xuống dưới ngưỡng cũ (900px) và kiểm từng thao tác: rê chuột lên tin, bôi đen chữ, chuột phải, mở bảng cảm xúc, mở danh sách người thả cảm xúc.

**Acceptance Scenarios**:

1. **Given** app chạy trên máy tính với cửa sổ rộng 600px, **When** nhìn màn hình, **Then** cột điều hướng bên trái vẫn hiện và dùng được.
2. **Given** cửa sổ rộng 600px và đang mở một hội thoại, **When** rê chuột lên một tin nhắn, **Then** hiện các nút hành động nhanh như ở cửa sổ lớn.
3. **Given** cửa sổ rộng 600px, **When** kéo chuột trên nội dung chữ của tin, **Then** chữ được bôi đen và copy được.
4. **Given** cửa sổ rộng 600px, **When** mở một menu/hộp chọn vốn là hộp thoại ở cửa sổ lớn, **Then** nó vẫn là hộp thoại/popup, không phải tấm trượt từ đáy.
5. **Given** app chạy trên điện thoại Android/iOS, **When** dùng như hôm nay, **Then** mọi giao diện và thao tác không đổi.

---

### User Story 2 - Cửa sổ hẹp: một khung, chuyển qua lại danh sách ↔ chat (Priority: P1)

Cửa sổ hẹp tới mức không đủ chỗ cho cả danh sách lẫn khung chat. App hiện cột điều hướng + một khung. Ở màn danh sách, bấm một hội thoại → khung chat thay chỗ danh sách, header chat có nút quay lại `<`. Bấm quay lại → về danh sách. Khi đang ở khung chat mà kéo cửa sổ rộng ra, danh sách và chat hiện song song, đúng hội thoại đang mở.

**Why this priority**: Không có chế độ này thì cửa sổ hẹp hoặc bị chèn ép vỡ bố cục, hoặc phải rơi về giao diện điện thoại — đi ngược User Story 1.

**Independent Test**: Thu cửa sổ về ~600px, mở một hội thoại, quay lại, mở hội thoại khác; kéo rộng ra khi đang mở chat, rồi thu hẹp lại.

**Acceptance Scenarios**:

1. **Given** cửa sổ hẹp đang ở danh sách, **When** bấm một hội thoại, **Then** khung chat hiện thay danh sách, header có nút quay lại.
2. **Given** cửa sổ hẹp đang ở khung chat, **When** bấm nút quay lại, **Then** về danh sách hội thoại, không còn hội thoại được chọn.
3. **Given** cửa sổ hẹp đang ở khung chat hội thoại X, **When** kéo cửa sổ rộng qua ngưỡng hẹp, **Then** danh sách và chat hiện song song, khung chat vẫn là X, không mất nội dung đang soạn.
4. **Given** cửa sổ rộng đang mở hội thoại X, **When** thu hẹp qua ngưỡng hẹp, **Then** khung chat X được giữ và hiện nút quay lại.
5. **Given** cửa sổ rộng chưa chọn hội thoại nào (màn chào), **When** thu hẹp, **Then** hiện danh sách hội thoại.
6. **Given** cửa sổ ở chế độ rộng hoặc trung bình, **When** nhìn header chat, **Then** không có nút quay lại.

---

### User Story 3 - Panel thông tin/tìm kiếm thành ngăn kéo phủ khi thiếu chỗ (Priority: P2)

Cửa sổ vừa phải (đủ cho danh sách + chat nhưng không đủ thêm panel). Người dùng bấm nút mở thông tin hội thoại: panel trượt vào từ bên phải, phủ lên phần khung chat; phần chat còn lộ phía sau tối đi. Bấm vào vùng tối hoặc bấm lại nút → panel đóng. Tương tự với tìm kiếm trong hội thoại. Kéo cửa sổ rộng ra khi panel đang mở → panel chuyển sang nằm cạnh khung chat.

**Why this priority**: Hôm nay panel đơn giản là không mở được ở cửa sổ vừa — mất tính năng, nhưng không phá thao tác chính như US1/US2.

**Independent Test**: Đặt cửa sổ ở độ rộng trung bình, mở/đóng panel thông tin bằng nút và bằng vùng tối; mở tìm kiếm; kéo rộng/hẹp khi panel đang mở.

**Acceptance Scenarios**:

1. **Given** cửa sổ trung bình đang mở hội thoại, **When** bấm nút thông tin, **Then** panel trượt vào từ phải, phủ lên khung chat, không phủ cột điều hướng và danh sách.
2. **Given** ngăn kéo đang mở, **When** bấm vào vùng tối, **Then** ngăn kéo đóng.
3. **Given** ngăn kéo đang mở, **When** nhấn phím Esc, **Then** ngăn kéo đóng.
4. **Given** ngăn kéo thông tin đang mở, **When** bấm nút tìm kiếm trong hội thoại, **Then** ngăn kéo chuyển sang nội dung tìm kiếm (hai panel loại trừ nhau như hôm nay).
5. **Given** ngăn kéo đang mở, **When** kéo cửa sổ rộng qua ngưỡng rộng, **Then** panel chuyển sang nằm cạnh khung chat, vẫn mở.
6. **Given** panel nằm cạnh ở cửa sổ rộng, **When** thu hẹp qua ngưỡng rộng, **Then** panel thành ngăn kéo, vẫn mở.
7. **Given** cửa sổ hẹp (một khung) đang ở khung chat, **When** bấm nút thông tin, **Then** panel là ngăn kéo phủ khung chat.

---

### Edge Cases

- Kéo cửa sổ qua lại quanh ngưỡng liên tục: bố cục đổi đúng mỗi lần, không nháy trạng thái trung gian sai, không mất nội dung đang soạn, không mất vị trí cuộn tin.
- Đang mở một hộp thoại/menu rồi thu hẹp cửa sổ: hộp thoại vẫn hiện, không bị đổi kiểu giữa chừng.
- Tab quản trị (admin), tab tài liệu, tab lưu trữ ở cửa sổ hẹp: vẫn chọn được từ cột điều hướng, khung nội dung chiếm phần còn lại.
- Cửa sổ nhỏ hơn mức tối thiểu hợp lý (vd < 360px ngang): không tràn/lỗi đỏ; nội dung có thể chật nhưng không vỡ.
- Mở hội thoại từ thông báo / đường dẫn khi cửa sổ hẹp: vào thẳng khung chat có nút quay lại.
- Cuộc gọi, trình xem ảnh toàn màn hình: không bị ảnh hưởng bởi thay đổi này (vẫn toàn cửa sổ).
- Web trên máy tính bảng / điện thoại: giữ nguyên như hôm nay.

## Requirements *(mandatory)*

### Functional Requirements

**Trục bố cục (số cột theo độ rộng)**

- **FR-001**: Trên máy tính, app MUST chia bố cục thành 3 chế độ theo độ rộng cửa sổ: **rộng**, **trung bình**, **hẹp**.
- **FR-002**: Chế độ rộng MUST hiện: cột điều hướng + danh sách + khung chat, và panel thông tin/tìm kiếm (khi mở) nằm cạnh khung chat.
- **FR-003**: Chế độ trung bình MUST hiện: cột điều hướng + danh sách + khung chat; panel thông tin/tìm kiếm (khi mở) là ngăn kéo phủ.
- **FR-004**: Chế độ hẹp MUST hiện: cột điều hướng + đúng một khung — danh sách khi chưa chọn hội thoại, khung chat khi đã chọn.
- **FR-005**: Ở chế độ hẹp, header khung chat MUST có nút quay lại về danh sách; ở chế độ rộng/trung bình MUST NOT có nút này.
- **FR-006**: Đổi chế độ khi thay đổi kích thước cửa sổ MUST giữ nguyên hội thoại đang mở, nội dung đang soạn và trạng thái mở/đóng của panel.
- **FR-007**: Cột điều hướng MUST luôn hiện trên máy tính ở cả 3 chế độ.

**Ngăn kéo panel**

- **FR-008**: Ở chế độ trung bình và hẹp, panel thông tin/tìm kiếm MUST trượt vào từ bên phải, phủ lên khung chat, kèm lớp làm tối phần chat còn lộ; MUST NOT phủ cột điều hướng.
- **FR-009**: Ngăn kéo MUST đóng khi bấm vùng tối, bấm lại nút mở, hoặc nhấn Esc.
- **FR-010**: Panel thông tin và tìm kiếm MUST tiếp tục loại trừ nhau như hiện tại, ở mọi chế độ.
- **FR-011**: Ngăn kéo MUST có cùng nội dung và chức năng như panel nằm cạnh.

**Trục tương tác (theo nền tảng, không theo độ rộng)**

- **FR-012**: Trên máy tính, các thao tác kiểu máy tính MUST giữ nguyên ở mọi độ rộng cửa sổ, gồm: nút hành động khi rê chuột lên tin, tooltip, bôi đen/copy chữ trong tin, menu chuột phải, hộp thoại/popup thay cho tấm trượt từ đáy, thanh công cụ soạn tin kiểu máy tính, điều hướng trước/sau và thanh bên trong trình xem ảnh.
- **FR-013**: Trên Android và iOS (điện thoại và máy tính bảng, cả app gốc lẫn web chạy trên các hệ này), giao diện và thao tác MUST giữ nguyên như trước tính năng này ở mọi độ rộng.
- **FR-014**: Mỗi chỗ trong app đang chọn giữa "kiểu điện thoại" và "kiểu máy tính" MUST được phân loại rõ là quyết định **bố cục** (theo độ rộng) hay **tương tác** (theo nền tảng); không còn chỗ nào dùng độ rộng để quyết định kiểu tương tác trên máy tính.

**An toàn**

- **FR-015**: Cuộc gọi, trình xem ảnh/tệp toàn màn hình, màn đăng nhập và các màn toàn cửa sổ khác MUST không đổi hành vi.
- **FR-016**: Ở mọi độ rộng ≥ 360px, bố cục MUST không tràn (không có lỗi hiển thị tràn nội dung).

### Key Entities

- **Chế độ bố cục**: rộng / trung bình / hẹp — suy ra từ độ rộng cửa sổ; quyết định số cột và panel nằm cạnh hay ngăn kéo.
- **Kiểu tương tác**: máy tính / cảm ứng — suy ra từ nền tảng; quyết định hover, bôi đen chữ, menu, hộp thoại vs tấm trượt.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Trên máy tính, 100% thao tác liệt kê ở FR-012 dùng được ở cửa sổ rộng 600px giống hệt cửa sổ 1400px.
- **SC-002**: Trên điện thoại Android/iOS, 0 thay đổi giao diện nhìn thấy được so với trước (kiểm bằng bộ test giao diện hiện có vẫn xanh và smoke tay).
- **SC-003**: Đổi kích thước cửa sổ qua cả 3 ngưỡng khi đang soạn dở tin: nội dung đang soạn và hội thoại đang mở được giữ trong 100% lần thử.
- **SC-004**: Panel thông tin hội thoại mở được ở mọi độ rộng cửa sổ máy tính ≥ 360px (hôm nay chỉ mở được khi ≥ 1024px).
- **SC-005**: Người dùng chuyển danh sách ↔ chat ở cửa sổ hẹp trong tối đa 1 lần bấm mỗi chiều.

## Assumptions

- Ngưỡng (có thể tinh chỉnh ở plan): **hẹp** dưới ~800px (không đủ chỗ cho điều hướng + danh sách + khung chat tối thiểu); **rộng** từ ~1160px (đủ thêm panel 330px mà khung chat vẫn đủ đọc); giữa là **trung bình**.
- Chiều rộng danh sách và panel giữ như hiện tại, không cho kéo đổi kích thước (ngoài phạm vi).
- "Máy tính" = macOS, Windows, Linux, và trình duyệt chạy trên các hệ đó. Web trên điện thoại/tablet giữ hành vi hiện tại.
- Trên Android/iOS, luật cũ (một ngưỡng 900px quyết định cả bố cục lẫn tương tác) giữ nguyên để không đổi UI đang ổn định.
- Chỉ thay đổi phía giao diện; không đổi backend, API hay dữ liệu.
- Ngăn kéo có chiều rộng bằng panel hiện tại, nhưng không vượt quá phần lớn độ rộng khung chat ở cửa sổ rất hẹp.
