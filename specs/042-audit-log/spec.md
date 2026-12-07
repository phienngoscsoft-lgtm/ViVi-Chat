# Feature Specification: Nhật ký kiểm toán (Audit log)

**Feature Branch**: `042-audit-log`

**Created**: 2026-12-07

**Status**: Implemented

**Input**: "Nhật ký thao tác quản trị và đăng nhập (ai, làm gì, lúc nào, từ IP nào), giữ ≥ 12 tháng, có màn xem/lọc cho admin."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Ghi lại sự kiện bảo mật (Priority: P1)

Mỗi lần ai đó đăng nhập (thành công hay thất bại), đổi mật khẩu, hoặc admin thao tác lên tài khoản (tạo, sửa, đặt lại mật khẩu, cấp/thu quyền admin, khoá, mở khoá), hệ thống ghi một dòng nhật ký: thời điểm, ai làm, làm gì, lên ai, kết quả, địa chỉ IP và thiết bị.

**Why this priority**: Doanh nghiệp và luật (nhật ký hệ thống tối thiểu 12 tháng) yêu cầu truy vết được ai đã làm gì; không có nhật ký thì không điều tra được sự cố.

**Independent Test**: Đăng nhập sai một lần, admin đặt lại mật khẩu một người → bảng nhật ký có đúng hai dòng tương ứng với người làm, đối tượng, IP.

**Acceptance Scenarios**:

1. **Given** người dùng đăng nhập đúng, **When** đăng nhập, **Then** có dòng `LOGIN_SUCCEEDED` mang tài khoản, IP, thiết bị.
2. **Given** ai đó đăng nhập sai, **When** đăng nhập, **Then** có dòng `LOGIN_FAILED` mang tên đã gõ, lý do (mã lỗi) và IP; phản hồi cho người đăng nhập không đổi.
3. **Given** admin đặt lại mật khẩu cho `bob`, **When** thao tác xong, **Then** có dòng `USER_PASSWORD_RESET` với người làm là admin, đối tượng là `bob`.
4. **Given** thao tác admin bị từ chối (vd không đủ quyền), **When** gọi API, **Then** không ghi dòng thành công giả.
5. **Given** nhật ký không ghi được (lỗi DB), **When** thao tác chính chạy, **Then** thao tác chính vẫn hoàn tất; lỗi ghi nhật ký được log ở máy chủ.

### User Story 2 - Admin xem và lọc nhật ký (Priority: P1)

Admin mở màn "Nhật ký hoạt động" từ khu quản trị, xem các sự kiện mới nhất trước, lọc theo loại sự kiện và theo người, tải thêm khi cuộn.

**Why this priority**: Nhật ký không xem được thì chỉ có giá trị khi có người truy DB.

**Independent Test**: Admin mở màn, chọn lọc "Đăng nhập thất bại" → chỉ thấy các dòng đăng nhập thất bại.

**Acceptance Scenarios**:

1. **Given** admin, **When** mở màn nhật ký, **Then** thấy sự kiện mới nhất trước với thời gian, loại sự kiện (tiếng Việt/Anh), người làm, đối tượng, IP, kết quả.
2. **Given** admin chọn một loại sự kiện, **When** lọc, **Then** danh sách chỉ còn loại đó.
3. **Given** người dùng thường, **When** gọi API nhật ký, **Then** bị từ chối 403.

### User Story 3 - Giữ nhật ký đủ thời hạn (Priority: P2)

Nhật ký được giữ tối thiểu 12 tháng (mặc định ~13 tháng), sau đó tự dọn để DB không phình vô hạn.

**Acceptance Scenarios**:

1. **Given** dòng nhật ký cũ hơn thời hạn giữ, **When** tác vụ dọn hằng ngày chạy, **Then** dòng đó bị xoá; dòng mới hơn được giữ.
2. **Given** admin cấu hình thời hạn dưới 365 ngày, **When** máy chủ khởi động, **Then** hệ thống vẫn giữ tối thiểu 365 ngày.

### Edge Cases

- Đăng nhập sai với tên dài bất thường hoặc ký tự lạ → cắt theo giới hạn cột, không làm hỏng việc ghi.
- Tác vụ chạy ngầm (không có request HTTP) → IP và thiết bị để trống.
- Người dùng bị xoá thật sau này → dòng nhật ký vẫn còn, giữ tên tại thời điểm ghi.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Hệ thống MUST ghi sự kiện: đăng nhập thành công, đăng nhập thất bại, tự đổi mật khẩu, admin tạo / sửa hồ sơ / đặt lại mật khẩu / đổi quyền / khoá / mở khoá tài khoản.
- **FR-002**: Mỗi sự kiện MUST có: thời điểm, loại, kết quả (thành công/thất bại), người làm (id + tên tại thời điểm ghi, có thể rỗng với đăng nhập thất bại không xác định được tài khoản), đối tượng (id + nhãn, nếu có), chi tiết ngắn, IP client, chuỗi thiết bị (User-Agent) đã cắt ngắn.
- **FR-003**: Sự kiện MUST NOT chứa mật khẩu, token hay mật khẩu tạm.
- **FR-004**: Ghi nhật ký thất bại MUST NOT làm thất bại thao tác chính; đăng nhập thất bại vẫn được ghi dù giao dịch đăng nhập bị huỷ.
- **FR-005**: Admin MUST xem được danh sách sự kiện mới nhất trước, phân trang, lọc theo loại, người làm, đối tượng, khoảng thời gian.
- **FR-006**: Chỉ admin đang hoạt động MUST xem được nhật ký.
- **FR-007**: Sự kiện MUST được giữ tối thiểu 365 ngày (mặc định 400) và tự dọn hằng ngày khi quá hạn.
- **FR-008**: Không có API sửa hay xoá từng dòng nhật ký.

### Key Entities

- **Sự kiện kiểm toán**: một dòng bất biến mô tả một hành động bảo mật đã xảy ra.

## Success Criteria *(mandatory)*

- **SC-001**: 100% các hành động trong FR-001 sinh đúng một dòng nhật ký.
- **SC-002**: Admin tìm được mọi lần đăng nhập thất bại của một tài khoản trong 3 thao tác.
- **SC-003**: Không có mật khẩu xuất hiện trong bảng nhật ký (kiểm bằng test).
- **SC-004**: Nhật ký cũ hơn thời hạn bị dọn trong vòng 24 giờ.

## Assumptions

- Phạm vi v1 là sự kiện tài khoản & bảo mật; không ghi thao tác chat thường (gửi tin, tạo nhóm). Các feature 043–045 (2FA, lưu giữ, xuất/xoá dữ liệu) sẽ ghi thêm loại sự kiện của mình.
- Không xuất nhật ký ra file / SIEM ở v1.
