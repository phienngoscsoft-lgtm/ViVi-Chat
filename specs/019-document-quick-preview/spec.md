# Feature Specification: Xem nhanh tài liệu đính kèm trong app

**Feature Branch**: `019-document-quick-preview`

**Created**: 2026-07-17

**Status**: Draft

**Input**: User description: "Xem nhanh tài liệu đính kèm ngay trong app (quick preview) trước khi tải về máy — lấy trải nghiệm Zalo làm chuẩn. Tap tài liệu → xem nhanh trong app; chỉ khi cần thì mới tải hẳn về máy."

## Tóm tắt

Hiện nay khi người nhận chạm vào một tài liệu trong khung chat, ứng dụng lập tức tải file về / đẩy ra ứng dụng ngoài, không có bước "xem nhanh". Chỉ ảnh mới xem được ngay trong app. Phản hồi của khách hàng (lấy Zalo làm chuẩn): chạm vào tài liệu nên **xem nhanh ngay trong app**, còn **tải hẳn về máy chỉ là hành động tùy chọn khi thật sự cần**.

Feature này đảo lại hành vi mặc định cho các định dạng xem nhanh được (giai đoạn 1: **PDF, ảnh, video**): chạm = xem nhanh in-app; trong màn xem nhanh có nút "Tải về máy". Các định dạng không hỗ trợ xem nhanh (docx, xlsx, pptx, zip…) giữ nguyên hành vi tải về / mở bằng app ngoài như hiện tại.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Xem nhanh tài liệu PDF trong app (Priority: P1)

Người nhận thấy một file PDF trong khung chat. Họ chạm vào để đọc lướt nội dung ngay mà không phải chờ tải về máy hay chuyển sang ứng dụng khác. Sau khi xem xong họ đóng lại và tiếp tục trò chuyện; file không bị lưu vào bộ nhớ máy trừ khi họ chủ động chọn tải về.

**Why this priority**: Đây chính là điểm khách hàng phàn nàn — PDF là loại tài liệu phổ biến nhất và hiện đang buộc phải tải về mới xem được. Giải quyết được nó là giải quyết phần lớn nhu cầu, và tự nó đã là một MVP có giá trị.

**Independent Test**: Gửi một file PDF vào hội thoại, chạm vào nó ở phía người nhận, xác nhận nội dung PDF hiển thị ngay trong app (cuộn/zoom được nhiều trang) mà không có file nào được ghi vào bộ nhớ máy.

**Acceptance Scenarios**:

1. **Given** một tin nhắn chứa file PDF hợp lệ trong hội thoại, **When** người dùng chạm vào tài liệu đó, **Then** nội dung PDF mở ra ngay trong app ở chế độ xem nhanh, không tải về bộ nhớ máy.
2. **Given** đang ở màn xem nhanh PDF nhiều trang, **When** người dùng vuốt/cuộn và phóng to, **Then** có thể xem hết các trang và zoom nội dung mượt mà.
3. **Given** đang ở màn xem nhanh PDF, **When** người dùng chọn "Tải về máy", **Then** file được lưu xuống bộ nhớ máy (như hành vi tải về hiện tại) và có phản hồi xác nhận đã tải xong.
4. **Given** đang ở màn xem nhanh, **When** người dùng đóng màn xem, **Then** quay lại khung chat ở đúng vị trí cũ và không có file rác lưu lại trên máy.

---

### User Story 2 - Xem nhanh ảnh và video nhất quán (Priority: P2)

Người nhận chạm vào ảnh hoặc video trong khung chat và xem ngay trong app bằng cùng một trải nghiệm xem nhanh thống nhất với tài liệu; trong màn xem cũng có tùy chọn tải về máy khi cần.

**Why this priority**: Ảnh (và một phần video) đã xem được in-app, nhưng cần thống nhất để mọi loại "xem nhanh được" đều có chung mô hình: mặc định xem nhanh + nút tải về. Không phá vỡ trải nghiệm ảnh đang chạy tốt, chỉ bổ sung tính nhất quán và nút tải về nếu còn thiếu.

**Independent Test**: Gửi một ảnh và một video, chạm vào từng cái ở phía người nhận, xác nhận mở xem nhanh in-app và có nút "Tải về máy" hoạt động.

**Acceptance Scenarios**:

1. **Given** một tin nhắn chứa ảnh, **When** người dùng chạm vào, **Then** ảnh mở ở chế độ xem nhanh toàn màn hình, không tự tải về máy.
2. **Given** một tin nhắn chứa video, **When** người dùng chạm vào, **Then** video mở ở chế độ xem nhanh và phát được, không tự tải về máy.
3. **Given** đang xem nhanh ảnh hoặc video, **When** người dùng chọn "Tải về máy", **Then** file được lưu xuống bộ nhớ máy.

---

### User Story 3 - Định dạng không xem nhanh được vẫn tải về gọn gàng (Priority: P3)

Người nhận chạm vào một tài liệu không hỗ trợ xem nhanh (ví dụ docx, xlsx, pptx, zip). App cho biết định dạng này chưa xem nhanh được và cho phép tải về máy / mở bằng ứng dụng ngoài — không để người dùng bối rối vì "chạm mà không có gì xảy ra".

**Why this priority**: Đảm bảo phần còn lại ngoài phạm vi xem nhanh không bị thoái lui và không gây khó hiểu. Là lưới an toàn về trải nghiệm, không phải giá trị cốt lõi nên để P3.

**Independent Test**: Gửi một file docx, chạm vào ở phía người nhận, xác nhận app đưa ra lựa chọn tải về / mở bằng app ngoài thay vì cố mở xem nhanh và thất bại.

**Acceptance Scenarios**:

1. **Given** một tin nhắn chứa file định dạng không hỗ trợ xem nhanh, **When** người dùng chạm vào, **Then** app cho phép tải về máy / mở bằng ứng dụng ngoài (hành vi như hiện tại).
2. **Given** một file định dạng không hỗ trợ xem nhanh, **When** người dùng nhìn vào thẻ file, **Then** không có gợi ý sai rằng file này xem nhanh được.

---

### Edge Cases

- **Link truy cập hết hạn**: quyền truy cập file có thời hạn ngắn. Khi người dùng chạm để xem nhanh mà link đã hết hạn, app phải tự làm mới quyền truy cập trước khi mở, tương tự luồng ảnh hiện có; nếu vẫn thất bại thì báo lỗi thân thiện, không treo màn hình.
- **Không còn quyền truy cập**: nếu người dùng đã rời khỏi hội thoại / bị thu hồi quyền, mở xem nhanh phải báo "không có quyền xem tài liệu này" thay vì hiển thị lỗi kỹ thuật.
- **Mất mạng khi đang tải nội dung xem nhanh**: hiển thị trạng thái đang tải, và thông báo lỗi kèm tùy chọn thử lại nếu không tải được.
- **File PDF hỏng / rỗng / quá lớn**: nếu không render được nội dung xem nhanh, app báo không xem nhanh được và vẫn cho phép tải về máy.
- **Khác biệt nền tảng**: cùng một tài liệu phải xem nhanh được trên mobile, web và desktop; nếu một nền tảng cụ thể không thể render một loại nội dung, phải suy biến an toàn về tải-về thay vì báo lỗi cụt.
- **Tải về khi file đã có sẵn / trùng tên**: hành vi tải về giữ như hiện tại, không hồi quy.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Khi người dùng chạm vào một tài liệu thuộc định dạng xem nhanh được (giai đoạn 1: PDF, ảnh, video), hệ thống MUST mở chế độ xem nhanh ngay trong app thay vì tải file về bộ nhớ máy.
- **FR-002**: Ở chế độ xem nhanh, hệ thống MUST cung cấp hành động "Tải về máy" cho phép người dùng chủ động lưu file xuống bộ nhớ, tái sử dụng luồng tải về hiện có.
- **FR-003**: Hệ thống MUST hỗ trợ xem nhanh PDF với khả năng cuộn qua nhiều trang và phóng to/thu nhỏ nội dung.
- **FR-004**: Hệ thống MUST cho phép xem nhanh ảnh và video ngay trong app với mô hình nhất quán (mặc định xem nhanh, có nút tải về).
- **FR-005**: Với các định dạng KHÔNG hỗ trợ xem nhanh (ví dụ docx, xlsx, pptx, zip và định dạng khác), hệ thống MUST giữ hành vi hiện tại là tải về máy / mở bằng ứng dụng ngoài, và không được gợi ý sai rằng file đó xem nhanh được.
- **FR-006**: Trước khi mở xem nhanh, hệ thống MUST đảm bảo quyền truy cập tài liệu còn hiệu lực; nếu quyền truy cập đã hết hạn, hệ thống MUST tự làm mới rồi mới mở.
- **FR-007**: Nếu người dùng không còn quyền truy cập tài liệu, hệ thống MUST hiển thị thông báo dễ hiểu ("không có quyền xem") thay vì lỗi kỹ thuật, và không mở xem nhanh.
- **FR-008**: Nếu không render được nội dung xem nhanh (file hỏng, định dạng lỗi, nền tảng không hỗ trợ), hệ thống MUST thông báo rõ và vẫn cho phép tải về máy.
- **FR-009**: Khi đóng chế độ xem nhanh, hệ thống MUST đưa người dùng về đúng vị trí trong khung chat và KHÔNG để lại file tạm hiển thị như đã lưu vào bộ nhớ máy của người dùng.
- **FR-010**: Tính năng xem nhanh MUST hoạt động trên tất cả nền tảng mục tiêu (mobile iOS/Android, web, desktop macOS/Windows/Linux); nếu một nền tảng không thể xem nhanh một loại nội dung, MUST suy biến an toàn về hành vi tải về.
- **FR-011**: Trong lúc tải nội dung để xem nhanh, hệ thống MUST hiển thị trạng thái đang tải và xử lý lỗi mạng bằng thông báo kèm tùy chọn thử lại.

### Key Entities *(include if feature involves data)*

- **Tài liệu đính kèm (Attachment)**: file gắn trong một tin nhắn. Thuộc tính liên quan tới feature: loại nội dung (ảnh / video / tài liệu), định dạng cụ thể (ví dụ PDF vs docx), tên file, kích thước, và quyền/liên kết truy cập có thời hạn. Feature này chỉ *đọc* các thuộc tính đó để quyết định xem nhanh hay tải về; không thay đổi cách lưu trữ hay cấu trúc dữ liệu attachment.
- **Chế độ xem nhanh (Quick Preview)**: một trạng thái xem tạm thời trong app cho một attachment, không tạo bản lưu cố định trên máy người dùng; luôn kèm hành động tải về.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% tài liệu PDF, ảnh và video hợp lệ mở được ở chế độ xem nhanh in-app khi người dùng chạm vào, trên cả ba nhóm nền tảng (mobile, web, desktop).
- **SC-002**: Khi chạm vào tài liệu xem-nhanh-được, mặc định KHÔNG có file nào được ghi vào bộ nhớ máy người dùng; file chỉ được lưu khi người dùng chủ động chọn "Tải về máy" (đo bằng: không xuất hiện file trong bộ nhớ sau thao tác xem nhanh).
- **SC-003**: Người dùng nhìn thấy nội dung PDF trong vòng 3 giây kể từ khi chạm, với file kích thước thông thường và mạng ổn định.
- **SC-004**: 100% định dạng không hỗ trợ xem nhanh vẫn tải về / mở bằng app ngoài được như trước (không hồi quy chức năng đang chạy).
- **SC-005**: Mọi trường hợp lỗi (hết quyền, hết hạn link, mất mạng, file hỏng) đều hiển thị thông báo dễ hiểu và không làm treo/kẹt màn hình.

## Assumptions

- **Backend không thay đổi**: tái sử dụng cơ chế cấp quyền truy cập file có thời hạn ngắn đang có (link truy cập tạm, có kiểm tra quyền thành viên hội thoại). Feature này thuần phía ứng dụng client.
- **Phạm vi định dạng giai đoạn 1**: chỉ PDF, ảnh, video được xem nhanh in-app. Định dạng Office (docx/xlsx/pptx) và khác nằm ngoài phạm vi đợt này (đã chốt với người yêu cầu) do không render native được và phương án viewer online kéo theo vấn đề riêng tư — sẽ cân nhắc ở đợt sau.
- **Tái dùng luồng tải về hiện có**: hành động "Tải về máy" dùng lại cơ chế tải/lưu file đang chạy (share sheet trên mobile, chọn thư mục trên desktop, tải blob trên web) — không thiết kế lại.
- **Ảnh/video đã có nền tảng xem in-app**: story 2 chủ yếu là thống nhất trải nghiệm và đảm bảo có nút tải về, không xây lại từ đầu.
- **"Xem nhanh" là tạm thời**: nội dung có thể được nạp vào bộ nhớ tạm để hiển thị, nhưng không được coi là "đã lưu vào máy người dùng" và không hiện diện như file người dùng chủ động tải.
