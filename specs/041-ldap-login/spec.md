# Feature Specification: Đăng nhập bằng LDAP / Active Directory

**Feature Branch**: `041-ldap-login`

**Created**: 2026-12-07

**Status**: Implemented

**Input**: User description: "Đăng nhập bằng LDAP / Active Directory cho bản cài on-premise (ViVi-Chat). Doanh nghiệp có sẵn Active Directory hoặc OpenLDAP cho nhân viên đăng nhập bằng tài khoản công ty ngay trên màn đăng nhập hiện tại, không cần admin tạo tài khoản tay."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Nhân viên đăng nhập bằng tài khoản công ty (Priority: P1)

Công ty đã có danh bạ tài khoản tập trung (Active Directory hoặc OpenLDAP). Quản trị viên IT bật kết nối danh bạ trong cấu hình máy chủ chat. Nhân viên mở app, gõ tên đăng nhập và mật khẩu domain quen thuộc vào màn đăng nhập hiện có, và vào được app ngay — kể cả lần đầu, khi chưa ai tạo tài khoản chat cho họ. Hồ sơ (tên hiển thị, email, phòng ban, chức danh) được điền sẵn từ danh bạ.

**Why this priority**: Đây là toàn bộ giá trị của tính năng: bỏ việc admin tạo tay từng tài khoản và cho nhân viên dùng đúng một mật khẩu công ty.

**Independent Test**: Bật kết nối tới một danh bạ thử có tài khoản `alice`, đăng nhập bằng `alice` + mật khẩu domain trên app chưa từng có tài khoản `alice` → vào được app, hồ sơ có tên hiển thị và email lấy từ danh bạ.

**Acceptance Scenarios**:

1. **Given** kết nối danh bạ đang bật và `alice` có trong danh bạ, chưa có tài khoản chat, **When** `alice` đăng nhập đúng mật khẩu domain, **Then** hệ thống tạo tài khoản chat cho `alice`, điền hồ sơ từ danh bạ và cho vào app như một lần đăng nhập bình thường.
2. **Given** `alice` đã đăng nhập bằng danh bạ trước đó, **When** đăng nhập lại đúng mật khẩu domain, **Then** vào thẳng tài khoản cũ (cùng lịch sử chat), không tạo tài khoản thứ hai.
3. **Given** `alice` gõ sai mật khẩu domain, **When** đăng nhập, **Then** bị từ chối với đúng thông báo "sai thông tin đăng nhập" như khi gõ tên không tồn tại.
4. **Given** một tên không có trong danh bạ lẫn hệ thống, **When** đăng nhập, **Then** bị từ chối với cùng thông báo như sai mật khẩu.
5. **Given** cấu hình chỉ cho phép một nhóm danh bạ dùng chat và `bob` không thuộc nhóm đó, **When** `bob` đăng nhập đúng mật khẩu, **Then** bị từ chối với thông báo rõ là tài khoản chưa được cấp quyền dùng ứng dụng.
6. **Given** máy chủ danh bạ không liên lạc được, **When** nhân viên đăng nhập, **Then** nhận thông báo "không kết nối được máy chủ xác thực của công ty, thử lại sau" thay vì "sai mật khẩu".

---

### User Story 2 - Tài khoản nội bộ vẫn hoạt động song song (Priority: P1)

Tài khoản tạo trong app (đặc biệt tài khoản quản trị ban đầu) vẫn đăng nhập bằng mật khẩu nội bộ như trước, kể cả khi kết nối danh bạ bật hoặc máy chủ danh bạ đang hỏng. Một tài khoản nội bộ không bao giờ bị "chiếm" bởi người trong danh bạ có cùng tên đăng nhập.

**Why this priority**: Nếu bật danh bạ làm mất quyền vào của admin (khi danh bạ lỗi hoặc cấu hình sai) thì không ai sửa được hệ thống; nếu cho trùng tên tự liên kết thì người kiểm soát danh bạ có thể chiếm tài khoản admin.

**Independent Test**: Bật danh bạ, tắt máy chủ danh bạ, đăng nhập bằng tài khoản admin nội bộ → vẫn vào được.

**Acceptance Scenarios**:

1. **Given** tài khoản nội bộ `admin` và danh bạ đang bật, **When** `admin` đăng nhập bằng mật khẩu nội bộ, **Then** vào được app.
2. **Given** danh bạ cũng có một người tên `admin` với mật khẩu khác, **When** ai đó đăng nhập `admin` bằng mật khẩu domain đó, **Then** bị từ chối — tài khoản nội bộ chỉ nhận mật khẩu nội bộ.
3. **Given** máy chủ danh bạ không liên lạc được, **When** `admin` nội bộ đăng nhập, **Then** vẫn vào được bình thường.
4. **Given** kết nối danh bạ đang tắt (mặc định), **When** bất kỳ ai đăng nhập, **Then** hệ thống hành xử y như trước khi có tính năng này.

---

### User Story 3 - Mật khẩu do công ty quản lý (Priority: P2)

Với tài khoản đến từ danh bạ, mật khẩu thuộc về hệ thống của công ty. App không cho người dùng đổi mật khẩu trong app và không cho admin chat đặt lại mật khẩu của họ; giao diện ẩn các nút đó và màn quản trị đánh dấu rõ tài khoản nào đến từ danh bạ.

**Why this priority**: Tránh tình trạng hai mật khẩu song song gây nhầm lẫn và lỗ hổng (đặt lại mật khẩu trong app để vượt qua chính sách mật khẩu của công ty).

**Independent Test**: Đăng nhập bằng tài khoản danh bạ, mở cài đặt → không thấy mục Đổi mật khẩu; admin mở danh sách người dùng → tài khoản đó có nhãn "LDAP" và không có nút đặt lại mật khẩu.

**Acceptance Scenarios**:

1. **Given** người dùng đến từ danh bạ, **When** mở cài đặt tài khoản, **Then** không có mục đổi mật khẩu.
2. **Given** người dùng đến từ danh bạ, **When** gửi yêu cầu đổi mật khẩu trực tiếp tới máy chủ, **Then** bị từ chối với mã "mật khẩu do công ty quản lý".
3. **Given** admin xem danh sách người dùng, **When** nhìn một tài khoản đến từ danh bạ, **Then** thấy nhãn "LDAP" và không có thao tác đặt lại mật khẩu; nếu gọi thẳng máy chủ thì bị từ chối cùng mã trên.
4. **Given** admin khoá một tài khoản đến từ danh bạ trong app, **When** người đó đăng nhập đúng mật khẩu domain, **Then** bị chặn với thông báo tài khoản đã bị khoá như với tài khoản nội bộ.

### Edge Cases

- Tên đăng nhập chứa ký tự đặc biệt của truy vấn danh bạ (`*`, `(`, `)`, `\`) → được coi là chữ thường, không khớp lan sang người khác.
- Mật khẩu rỗng → luôn bị từ chối, không bao giờ được coi là đăng nhập thành công (nhiều máy chủ danh bạ coi bind mật khẩu rỗng là "ẩn danh thành công").
- Truy vấn danh bạ trả về nhiều hơn một người cho cùng tên → từ chối như sai thông tin, không đoán.
- Tên đăng nhập khác hoa thường giữa lần đăng nhập (`Alice` / `alice`) → cùng một tài khoản chat.
- Đã hết suất người dùng theo license → người mới từ danh bạ không được tạo tài khoản, nhận thông báo vượt giới hạn license như khi admin tạo tay; người đã có tài khoản vẫn vào bình thường.
- Danh bạ thiếu tên hiển thị → dùng tên đăng nhập làm tên hiển thị.
- Tài khoản dịch vụ dùng để tra danh bạ bị sai mật khẩu → coi là lỗi kết nối danh bạ (503), không phải lỗi của người dùng; ghi log cho admin.
- Danh bạ phản hồi chậm → bị cắt sau thời gian chờ cấu hình, trả lỗi kết nối danh bạ thay vì treo màn đăng nhập.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Hệ thống MUST cho phép quản trị viên máy chủ bật/tắt xác thực qua danh bạ bằng cấu hình máy chủ; mặc định tắt.
- **FR-002**: Cấu hình MUST gồm: địa chỉ máy chủ danh bạ (kết nối thường hoặc mã hoá), tuỳ chọn nâng cấp mã hoá trên kết nối thường, tài khoản dịch vụ để tra cứu, nhánh tìm kiếm người dùng, mẫu lọc theo tên đăng nhập (dùng được cho cả Active Directory và OpenLDAP), tên các thuộc tính chứa tên hiển thị / email / phòng ban / chức danh, nhóm được phép (tuỳ chọn), thời gian chờ kết nối và đọc.
- **FR-003**: Khi danh bạ bật, đăng nhập của một tên chưa có tài khoản hoặc có tài khoản nguồn danh bạ MUST được xác thực bằng danh bạ: tra người dùng bằng tài khoản dịch vụ, rồi xác minh mật khẩu bằng chính thông tin của người đó.
- **FR-004**: Tên đăng nhập MUST được thoát ký tự đặc biệt trước khi đưa vào truy vấn danh bạ.
- **FR-005**: Mật khẩu rỗng MUST bị từ chối trước khi liên lạc danh bạ.
- **FR-006**: Truy vấn phải trả về đúng một người dùng; không có hoặc nhiều hơn một MUST bị coi là sai thông tin đăng nhập.
- **FR-007**: Lần đăng nhập danh bạ thành công đầu tiên MUST tạo tài khoản chat mới đánh dấu nguồn danh bạ, đi qua kiểm tra suất license, và điền tên hiển thị, email, phòng ban, chức danh từ danh bạ (thiếu tên hiển thị thì dùng tên đăng nhập). Tài khoản này không có mật khẩu nội bộ dùng được.
- **FR-008**: Các lần đăng nhập sau MUST dùng lại tài khoản cũ và KHÔNG ghi đè hồ sơ người dùng đã chỉnh trong app.
- **FR-009**: Tài khoản nguồn nội bộ MUST luôn xác thực bằng mật khẩu nội bộ, kể cả khi danh bạ bật hoặc hỏng, và MUST NOT được xác thực bằng mật khẩu danh bạ dù trùng tên.
- **FR-010**: Sai mật khẩu và tên không tồn tại MUST trả cùng mã và thông báo như hành vi đăng nhập hiện tại (chống dò tài khoản).
- **FR-011**: Nếu cấu hình nhóm được phép và người dùng (đã xác minh đúng mật khẩu) không thuộc nhóm, hệ thống MUST từ chối với mã `LDAP_ACCESS_DENIED` (403).
- **FR-012**: Khi không liên lạc được danh bạ, hết thời gian chờ, hoặc tài khoản dịch vụ bị từ chối, hệ thống MUST trả mã `LDAP_UNAVAILABLE` (503) và ghi log cảnh báo (không ghi mật khẩu).
- **FR-013**: Tài khoản bị admin khoá MUST bị chặn với mã `ACCOUNT_DEACTIVATED` như hiện tại, bất kể nguồn.
- **FR-014**: Đổi mật khẩu của chính mình và admin đặt lại mật khẩu cho tài khoản nguồn danh bạ MUST bị từ chối với mã `PASSWORD_MANAGED_BY_LDAP` (400).
- **FR-015**: Thông tin người dùng trả về cho app MUST cho biết nguồn xác thực (`LOCAL` / `LDAP`).
- **FR-016**: App MUST ẩn mục đổi mật khẩu với người dùng nguồn danh bạ, và màn quản trị MUST hiện nhãn "LDAP" và ẩn thao tác đặt lại mật khẩu cho các tài khoản đó.
- **FR-017**: App MUST hiện thông báo thân thiện (tiếng Việt và tiếng Anh) cho `LDAP_ACCESS_DENIED`, `LDAP_UNAVAILABLE`, `PASSWORD_MANAGED_BY_LDAP`.
- **FR-018**: Mật khẩu người dùng và mật khẩu tài khoản dịch vụ MUST NOT xuất hiện trong log hay phản hồi lỗi.

### Key Entities

- **Người dùng**: thêm thuộc tính *nguồn xác thực* (`LOCAL` hoặc `LDAP`). Mọi tài khoản hiện có là `LOCAL`.
- **Cấu hình danh bạ**: thông tin kết nối và ánh xạ thuộc tính, thuộc về cấu hình máy chủ, không lưu trong dữ liệu ứng dụng.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Nhân viên có tài khoản danh bạ vào được app lần đầu chỉ bằng tên + mật khẩu domain, không cần admin thao tác gì, trong một lần đăng nhập.
- **SC-002**: Admin bật tính năng cho một công ty có sẵn danh bạ chỉ bằng chỉnh cấu hình máy chủ và khởi động lại, không cần sửa mã.
- **SC-003**: 100% lượt đăng nhập sai (sai mật khẩu, tên không có, mật khẩu rỗng, tên chứa ký tự đặc biệt) bị từ chối, và hai trường hợp "sai mật khẩu" / "tên không có" không phân biệt được qua phản hồi.
- **SC-004**: Khi danh bạ hỏng, tài khoản quản trị nội bộ vẫn đăng nhập được 100% và người dùng danh bạ nhận phản hồi lỗi trong tối đa thời gian chờ đã cấu hình (mặc định ≤ 10 giây), không treo.
- **SC-005**: Khi tính năng tắt, mọi kịch bản đăng nhập hiện có cho kết quả giống hệt trước.

## Assumptions

- Cấu hình danh bạ là cấu hình máy chủ (biến môi trường / tệp cấu hình), không có màn hình cài đặt trong app ở v1.
- Liên kết tài khoản chat với người trong danh bạ theo tên đăng nhập (không phân biệt hoa thường); đổi tên đăng nhập trong danh bạ sẽ tạo ra tài khoản chat mới — chấp nhận ở v1.
- Kiểm tra nhóm được phép dựa trên thuộc tính thành viên nhóm của người dùng (kiểu `memberOf`), phổ biến ở cả Active Directory và OpenLDAP có overlay memberof.
- Chứng chỉ của máy chủ danh bạ khi dùng kết nối mã hoá được tin cậy qua kho chứng chỉ của máy chủ Java; không có tuỳ chọn bỏ qua kiểm tra chứng chỉ.
- Đăng ký tự do (nếu đang bật) không đổi; tài khoản tạo qua đăng ký hay admin tạo tay đều là `LOCAL`.
- Ngoài phạm vi v1: ánh xạ nhóm danh bạ sang quyền admin, đồng bộ hồ sơ định kỳ, tự khoá khi tài khoản bị vô hiệu trong danh bạ (phiên đang mở vẫn sống tới khi hết hạn/thu hồi), SSO SAML/OIDC, màn cấu hình danh bạ trong app.
