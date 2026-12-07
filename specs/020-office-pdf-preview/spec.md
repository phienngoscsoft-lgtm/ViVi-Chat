# Feature Specification: Xem nhanh tài liệu Office (convert PDF nội bộ)

**Feature Branch**: `020-office-pdf-preview`

**Created**: 2026-07-17

**Status**: Đã triển khai (PIVOT)

> ⚠️ **ĐÃ PIVOT hướng triển khai (2026-07-17).** Bản convert Office→PDF nội bộ
> (Gotenberg/LibreOffice) mô tả trong spec/plan/research/contracts bên dưới đã
> được thử và **bỏ** vì convert Excel sang PDF cho trải nghiệm kém (bảng rộng bị
> cắt trang / gộp 1 trang chữ li ti). Hướng cuối cùng: **client mở Microsoft
> Office Online viewer** (mobile/web nhúng, desktop mở trình duyệt ngoài),
> **không convert ở backend**. Đánh đổi: tài liệu đi qua Microsoft; chỉ chạy ở
> production (link công khai). Xem tóm tắt hướng cuối trong `roadmap.md` (feature
> 020). Các artifact convert-PDF bên dưới giữ lại làm lịch sử quyết định.

**Input**: User description: "Xem nhanh tài liệu Office (docx/xlsx/pptx) ngay trong app bằng cách máy chủ tự chuyển đổi sang PDF (nội bộ, không qua bên thứ ba), cache lại, rồi client xem bằng DocumentViewer của feature 019."

## Tóm tắt

Feature 019 đã cho xem nhanh in-app với PDF/ảnh/video; tài liệu Office (Word/Excel/PowerPoint) vẫn phải tải về máy vì client không render Office được. Feature này bổ sung xem nhanh cho Office bằng cách **máy chủ chuyển đổi tài liệu sang PDF trong hạ tầng nội bộ** (không để dữ liệu đi qua viewer online của bên thứ ba — yêu cầu riêng tư), **lưu lại bản PDF** để lần sau mở nhanh, rồi client xem bản PDF đó bằng đúng màn xem nhanh đã có.

Nguyên tắc: chạm tài liệu Office là xem được ngay trong app; file gốc và bản chuyển đổi đều nằm trong hạ tầng của mình; khi có sự cố luôn còn đường tải file gốc về máy.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Xem nhanh tài liệu Office lần đầu (Priority: P1)

Người nhận thấy một file Word/Excel/PowerPoint trong khung chat. Họ chạm để xem ngay nội dung mà không phải tải về máy hay mở bằng ứng dụng khác. Vì đây là lần đầu, hệ thống cần một chút thời gian để chuẩn bị bản xem; trong lúc đó người dùng thấy trạng thái "đang chuẩn bị", rồi tài liệu hiện ra để đọc lướt.

**Why this priority**: Đây là giá trị cốt lõi khách hàng yêu cầu — Office là nhóm tài liệu công việc phổ biến nhất còn thiếu xem nhanh. Tự nó là một MVP hoàn chỉnh.

**Independent Test**: Gửi một file .docx, ở phía người nhận chạm vào; xác nhận sau bước "đang chuẩn bị" nội dung tài liệu hiển thị ngay trong app (dạng xem nhanh, cuộn/zoom), không có file nào được lưu vào bộ nhớ máy.

**Acceptance Scenarios**:

1. **Given** một tin nhắn chứa file Office hợp lệ chưa từng được xem nhanh, **When** người dùng chạm vào, **Then** hệ thống hiển thị trạng thái đang chuẩn bị rồi mở bản xem nhanh của tài liệu ngay trong app.
2. **Given** đang xem nhanh tài liệu Office, **When** người dùng cuộn và phóng to, **Then** xem được nhiều trang và zoom mượt như xem PDF.
3. **Given** đang xem nhanh tài liệu Office, **When** người dùng chọn "Tải về máy", **Then** hệ thống tải **file gốc** (đúng định dạng docx/xlsx/pptx) về bộ nhớ máy — không phải bản chuyển đổi.
4. **Given** đang chuẩn bị bản xem, **When** người dùng đóng lại giữa chừng, **Then** quay về khung chat bình thường, không treo.

---

### User Story 2 - Mở lại tức thì nhờ bản đã chuẩn bị sẵn (Priority: P2)

Sau khi một tài liệu Office đã được xem nhanh một lần, những lần mở sau — kể cả bởi người khác trong cùng hội thoại — hiển thị gần như tức thì, không phải chờ chuẩn bị lại.

**Why this priority**: Biến trải nghiệm từ "chờ mỗi lần" thành "chờ một lần cho cả nhóm", giảm tải hệ thống và nâng đáng kể cảm nhận nhanh. Phụ thuộc US1 nhưng tách riêng được để kiểm.

**Independent Test**: Mở một tài liệu Office hai lần liên tiếp (và bằng hai tài khoản khác nhau cùng hội thoại); xác nhận lần thứ hai mở nhanh hơn hẳn và không lặp lại bước "đang chuẩn bị".

**Acceptance Scenarios**:

1. **Given** một tài liệu Office đã được xem nhanh trước đó, **When** người dùng mở lại, **Then** bản xem hiện gần như tức thì, không chuẩn bị lại từ đầu.
2. **Given** người dùng A đã xem nhanh một tài liệu trong nhóm, **When** người dùng B (cùng hội thoại) chạm vào tài liệu đó, **Then** B cũng mở nhanh nhờ bản đã chuẩn bị sẵn.

---

### User Story 3 - Không chuẩn bị được thì vẫn tải về gọn gàng (Priority: P3)

Với tài liệu không chuyển đổi được (file hỏng, định dạng quá phức tạp, quá lớn, hoặc quá thời gian chờ), người dùng nhận thông báo rõ ràng và luôn có thể tải file gốc về máy — không bị kẹt màn hình.

**Why this priority**: Lưới an toàn, đảm bảo tính năng mới không làm mất khả năng lấy tài liệu vốn có. Không phải giá trị cốt lõi nên để P3.

**Independent Test**: Gửi một file Office cố tình hỏng, chạm vào; xác nhận hiện thông báo không xem nhanh được và có nút tải file gốc về máy hoạt động.

**Acceptance Scenarios**:

1. **Given** một tài liệu Office không chuyển đổi được, **When** người dùng chạm vào, **Then** sau khoảng thời gian chờ hợp lý hệ thống báo "không xem nhanh được" và mời tải file gốc về máy.
2. **Given** một định dạng ngoài phạm vi hỗ trợ xem nhanh, **When** người dùng chạm vào, **Then** hệ thống giữ hành vi tải về / mở app ngoài như hiện tại, không cố chuẩn bị bản xem rồi thất bại.

---

### Edge Cases

- **Mất quyền truy cập**: người dùng đã rời hội thoại / bị thu hồi quyền khi cố xem nhanh → thông báo "không có quyền xem tài liệu này", không chuẩn bị bản xem, không lộ nội dung.
- **Hai người mở cùng lúc một tài liệu chưa chuẩn bị**: không tạo ra hai lần chuẩn bị trùng lặp; cả hai cùng nhận được kết quả khi xong.
- **File gốc bị xoá/thu hồi**: bản xem đã chuẩn bị phải được dọn dẹp theo, không để rác tồn đọng và không cho xem nội dung của tin đã gỡ.
- **Chuyển đổi quá lâu**: có giới hạn thời gian chờ; quá hạn thì báo lỗi + mời tải về, không để người dùng chờ vô tận.
- **Tài liệu rỗng hoặc chỉ 1 trang trắng**: vẫn mở xem nhanh được (không coi là lỗi).
- **Sai lệch hiển thị nhỏ** so với bản gốc (font thay thế, giãn dòng): chấp nhận được ở mức xem nhanh; người dùng cần bản chuẩn xác thì tải file gốc.
- **Đa nền tảng**: xem nhanh Office phải hoạt động trên mobile, web, desktop; nếu một nền tảng không hiển thị được bản xem, suy biến an toàn về tải file gốc.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Khi người dùng chạm một tài liệu Office thuộc phạm vi hỗ trợ (Word doc/docx, Excel xls/xlsx, PowerPoint ppt/pptx), hệ thống MUST mở bản xem nhanh của tài liệu ngay trong app thay vì tải file về máy.
- **FR-002**: Hệ thống MUST chuẩn bị bản xem bằng cách chuyển đổi tài liệu **trong hạ tầng nội bộ**; nội dung tài liệu KHÔNG được gửi tới dịch vụ của bên thứ ba.
- **FR-003**: Trong lúc chuẩn bị bản xem lần đầu, hệ thống MUST hiển thị trạng thái "đang chuẩn bị" và tự mở bản xem khi hoàn tất.
- **FR-004**: Hệ thống MUST lưu lại bản xem đã chuẩn bị để các lần mở sau (bởi bất kỳ thành viên hội thoại nào) không phải chuẩn bị lại.
- **FR-005**: Ở màn xem nhanh, nút "Tải về máy" MUST tải **file gốc** đúng định dạng, không phải bản chuyển đổi.
- **FR-006**: Chỉ thành viên của hội thoại chứa tài liệu MUST được xem nhanh / kích hoạt chuẩn bị bản xem; người không có quyền MUST nhận thông báo "không có quyền xem" và không thấy nội dung (tái dùng cơ chế kiểm quyền hiện có).
- **FR-007**: Nếu chuẩn bị bản xem thất bại (file hỏng, quá phức tạp, quá lớn, quá thời gian chờ), hệ thống MUST thông báo rõ và cho phép tải file gốc về máy; KHÔNG được treo màn hình.
- **FR-008**: Định dạng ngoài phạm vi hỗ trợ xem nhanh MUST giữ hành vi tải về / mở app ngoài như hiện tại; hệ thống KHÔNG cố chuẩn bị bản xem cho chúng.
- **FR-009**: Hệ thống MUST giới hạn thời gian chờ chuẩn bị bản xem ở mức hợp lý và xử lý quá hạn như một thất bại (theo FR-007).
- **FR-010**: Khi nhiều người mở cùng một tài liệu chưa chuẩn bị gần như đồng thời, hệ thống MUST tránh chuẩn bị trùng lặp (idempotent) và phục vụ cùng một kết quả.
- **FR-011**: Khi file gốc bị xoá/thu hồi, hệ thống MUST dọn bản xem đã chuẩn bị tương ứng và không cho xem nội dung tài liệu của tin đã gỡ.
- **FR-012**: Xem nhanh Office MUST hoạt động trên tất cả nền tảng mục tiêu (mobile/web/desktop); nếu một nền tảng không hiển thị được bản xem, MUST suy biến an toàn về tải file gốc.

### Key Entities *(include if feature involves data)*

- **Tài liệu Office đính kèm**: file gắn trong tin nhắn, định dạng Word/Excel/PowerPoint. Thuộc tính liên quan: định dạng cụ thể, tên, kích thước, hội thoại chứa nó (để kiểm quyền), và **trạng thái bản xem** (chưa có / đang chuẩn bị / sẵn sàng / không chuẩn bị được).
- **Bản xem đã chuẩn bị (rendition)**: phiên bản có thể xem nhanh của một tài liệu Office, sinh ra từ file gốc, lưu trong hạ tầng nội bộ, gắn với tài liệu gốc và vòng đời của nó (bị dọn khi gốc bị xoá). Người dùng không tải bản này về — chỉ để xem.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 95% tài liệu Office thông dụng (docx/xlsx/pptx kích thước thường) mở được ở chế độ xem nhanh in-app khi người dùng chạm, trên cả ba nhóm nền tảng.
- **SC-002**: Lần mở **sau khi đã chuẩn bị** hiển thị nội dung trong vòng 3 giây (mạng ổn định) — ngang trải nghiệm xem PDF hiện có.
- **SC-003**: Lần mở **đầu tiên** (phải chuẩn bị) hoàn tất trong vòng 15 giây với tài liệu thông dụng, hoặc báo lỗi + mời tải về nếu vượt ngưỡng — không có trường hợp chờ vô tận.
- **SC-004**: 100% nội dung tài liệu được xử lý trong hạ tầng nội bộ; không có lưu lượng nào mang nội dung tài liệu ra dịch vụ bên thứ ba (kiểm chứng bằng rà soát luồng dữ liệu).
- **SC-005**: 100% trường hợp không chuẩn bị được vẫn cho phép tải file gốc về máy và không làm treo màn hình.
- **SC-006**: Sau khi file gốc bị xoá, bản xem tương ứng không còn truy cập được (không rò rỉ nội dung tin đã gỡ).

## Assumptions

- **Nối tiếp feature 019**: tái dùng màn xem nhanh (DocumentViewer) và cơ chế kiểm quyền truy cập / link tạm thời của attachment hiện có; feature này chủ yếu bổ sung khả năng "chuẩn bị bản xem" ở máy chủ và mở rộng dispatch phía client cho định dạng Office.
- **Chuyển đổi nội bộ bằng công cụ mã nguồn mở** (LibreOffice headless đóng gói qua Gotenberg) chạy trong hạ tầng của mình; không phụ thuộc dịch vụ ngoài. Đây là lựa chọn đã chốt với người yêu cầu (ưu tiên riêng tư hơn là độ trung thực layout tuyệt đối).
- **Chấp nhận sai lệch hiển thị nhỏ**: bản xem nhanh nhằm đọc lướt; ai cần bản chính xác 100% thì tải file gốc.
- **Cache dùng chung theo tài liệu**: một tài liệu chỉ chuẩn bị một lần, phục vụ mọi thành viên hội thoại; vòng đời bản xem gắn với file gốc.
- **Giới hạn tài nguyên**: có ngưỡng kích thước/thời gian chờ để bảo vệ máy chủ; vượt ngưỡng coi như không xem nhanh được và mời tải về.
- **Phụ thuộc hạ tầng mới**: cần bổ sung một dịch vụ chuyển đổi vào môi trường chạy (dev và triển khai thật). Ở môi trường thiếu dịch vụ này, tính năng suy biến an toàn về tải file gốc.
