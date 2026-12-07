# Feature Specification: User Authentication (Username + Password)

**Feature Branch**: `001-user-auth`

**Created**: 2026-05-14

**Status**: Draft

**Input**: User description: "Hệ thống xác thực user cho app-chat: đăng ký bằng username + password, đăng nhập trả về JWT app token (HS256, secret từ env), endpoint GET /api/me lấy thông tin user hiện tại, JWT filter bảo vệ mọi endpoint /api/** trừ /api/auth/**. Users lưu trong Postgres (bảng users: id UUID, username unique, password_hash bcrypt, display_name, created_at). Validation: username 3-32 ký tự alphanumeric+underscore, password tối thiểu 8 ký tự. Lỗi 409 nếu username tồn tại, 401 nếu sai credentials. Frontend Flutter có 2 screen Login/Register, lưu token vào secure storage, route guard tự redirect nếu chưa login."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Đăng ký tài khoản mới (Priority: P1)

Một người dùng mới mở app-chat lần đầu, chọn "Đăng ký", nhập username + password + tên hiển thị, rồi nhấn "Tạo tài khoản". Sau khi đăng ký thành công, họ được đưa thẳng vào màn hình chính của app (đã đăng nhập sẵn).

**Why this priority**: Không có đăng ký thì không có user → không có chat. Đây là điểm khởi đầu duy nhất để bước vào toàn bộ trải nghiệm sản phẩm.

**Independent Test**: Có thể test độc lập bằng cách: cài đặt app sạch, hoàn tất luồng đăng ký, kiểm tra app đã ở trạng thái logged-in (truy cập được endpoint thông tin user, có token được lưu trên thiết bị).

**Acceptance Scenarios**:

1. **Given** chưa có tài khoản nào trùng username "alice", **When** user gửi đăng ký với username "alice", password "secret123", display_name "Alice", **Then** hệ thống tạo tài khoản, trả về token đăng nhập, và frontend chuyển sang màn hình chính.
2. **Given** đã có tài khoản "alice", **When** user khác cũng đăng ký với username "alice", **Then** hệ thống từ chối với thông báo "Username đã tồn tại" (HTTP 409) và không tạo bản ghi mới.
3. **Given** user nhập username "ab" (2 ký tự) hoặc password "1234" (4 ký tự), **When** submit form, **Then** form hiển thị lỗi validation tại chỗ (chưa gọi server) và nút Tạo tài khoản bị disable.

---

### User Story 2 - Đăng nhập (Priority: P1)

Một user đã có tài khoản mở app từ thiết bị mới hoặc sau khi logout. Họ chọn "Đăng nhập", nhập username + password, nhận token, được đưa vào màn hình chính.

**Why this priority**: Đây là luồng quay lại app. Mọi user cũ đều dùng đường này. P1 song song với đăng ký.

**Independent Test**: Tạo sẵn một user qua API, mở app sạch, hoàn tất login form → kiểm tra điều hướng vào trang chủ và token được lưu.

**Acceptance Scenarios**:

1. **Given** user "alice" đã tồn tại với password "secret123", **When** đăng nhập đúng credential, **Then** nhận về token hợp lệ và app chuyển vào màn hình chính.
2. **Given** user "alice" đã tồn tại, **When** đăng nhập với password sai, **Then** hệ thống trả lỗi 401, form hiển thị "Sai username hoặc password" và không tiết lộ thông tin user có tồn tại hay không.
3. **Given** username chưa từng được đăng ký, **When** đăng nhập với username đó, **Then** hệ thống cũng trả 401 với cùng thông báo (chống user enumeration).

---

### User Story 3 - Phiên đăng nhập tự duy trì (Priority: P1)

Một user sau khi đăng nhập tắt app rồi mở lại. App tự nhận diện token đã lưu, gọi API kiểm tra token còn hợp lệ, rồi đưa thẳng họ vào màn hình chính mà không bắt nhập lại.

**Why this priority**: Bắt user nhập lại mỗi lần mở app là trải nghiệm tệ tới mức coi như không có app. Đây là phần đóng kín vòng UX với US1 và US2 — không có US3 thì US1/US2 chỉ có giá trị lần đầu.

**Independent Test**: Đăng nhập, đóng app hoàn toàn, mở lại → kiểm tra app vào màn hình chính trực tiếp; với token bị tay người xoá khỏi storage → app vào màn hình Login.

**Acceptance Scenarios**:

1. **Given** thiết bị đã có token hợp lệ trong secure storage, **When** mở app, **Then** app gọi endpoint "thông tin user hiện tại" thành công và vào màn hình chính.
2. **Given** không có token trong storage, **When** mở app, **Then** app chuyển sang màn hình Login.
3. **Given** token trong storage đã hết hạn hoặc bị giả mạo, **When** mở app và gọi endpoint thông tin user, **Then** API trả 401, app xoá token, đưa user về màn hình Login.

---

### User Story 4 - Bảo vệ API nội bộ (Priority: P1)

Khi bất kỳ thành phần nào (frontend đã đăng nhập, hoặc tool ngoài) gọi tới các endpoint nghiệp vụ của hệ thống (sau này là chat, danh bạ, ...), hệ thống chỉ phục vụ nếu request mang token hợp lệ; ngược lại trả lỗi 401.

**Why this priority**: Mọi feature backend sau này (DM, room, history, file) đều phụ thuộc vào lớp bảo vệ này. Không có nó, dữ liệu user lộ ra ngoài.

**Independent Test**: Gọi một endpoint nghiệp vụ bất kỳ không kèm token → 401; cùng request kèm token hợp lệ → 200; gọi endpoint đăng ký/đăng nhập không cần token → vẫn 200/4xx theo nghiệp vụ.

**Acceptance Scenarios**:

1. **Given** một endpoint nội bộ yêu cầu auth, **When** gọi không kèm token, **Then** nhận 401.
2. **Given** request kèm token giả/hết hạn/sai chữ ký, **When** gọi, **Then** nhận 401.
3. **Given** request đăng ký hoặc đăng nhập, **When** gọi không kèm token, **Then** không bị chặn bởi lớp auth (xử lý theo nghiệp vụ riêng).

---

### Edge Cases

- **Username trùng nhưng khác hoa thường** ("Alice" vs "alice"): hệ thống coi là **trùng** — username được so sánh không phân biệt hoa thường để tránh user nhầm lẫn.
- **Password chứa khoảng trắng / ký tự đặc biệt**: được chấp nhận miễn là đủ tối thiểu 8 ký tự; không được tự cắt khoảng trắng hai đầu.
- **Server restart**: token đã phát phải vẫn còn hợp lệ tới khi hết hạn (không bị reset do app restart).
- **Mất secret server**: nếu secret bị rotate, tất cả token đã phát trở nên không hợp lệ → user phải đăng nhập lại. Đây là trade-off chấp nhận được cho v1.
- **Concurrent đăng ký cùng username**: hai request song song cùng username → đúng một request thành công, request còn lại nhận 409.
- **Token bị copy sang thiết bị khác**: trong v1, token được coi là bearer — ai có token đều dùng được. Không có bind theo device.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Hệ thống MUST cho phép user mới đăng ký tài khoản bằng cách cung cấp username, password và tên hiển thị.
- **FR-002**: Hệ thống MUST từ chối đăng ký nếu username (so sánh không phân biệt hoa thường) đã tồn tại, trả mã lỗi rõ ràng "đã tồn tại".
- **FR-003**: Hệ thống MUST kiểm tra username dài 3-32 ký tự, chỉ gồm chữ cái latin, số và dấu gạch dưới; nếu vi phạm trả lỗi validation cụ thể.
- **FR-004**: Hệ thống MUST kiểm tra password dài tối thiểu 8 ký tự; nếu vi phạm trả lỗi validation cụ thể.
- **FR-005**: Hệ thống MUST lưu password ở dạng đã băm bằng thuật toán băm mật khẩu chậm có salt; KHÔNG được lưu password gốc ở bất cứ đâu.
- **FR-006**: Hệ thống MUST cấp một token đăng nhập ngắn hạn ngay sau khi đăng ký thành công để user vào app mà không phải đăng nhập lại.
- **FR-007**: Hệ thống MUST cho phép đăng nhập bằng username + password; nếu credential đúng → cấp token mới.
- **FR-008**: Hệ thống MUST trả lỗi đăng nhập sai (mã 401) với CÙNG một thông báo cho hai trường hợp "user không tồn tại" và "password sai", để tránh tiết lộ user nào đã tồn tại.
- **FR-009**: Hệ thống MUST cung cấp endpoint trả thông tin user hiện tại (id, username, tên hiển thị, thời điểm tạo) dựa trên token đính kèm trong request.
- **FR-010**: Hệ thống MUST từ chối (mã 401) mọi request tới endpoint nghiệp vụ nếu token thiếu, sai chữ ký, hết hạn, hoặc trỏ tới user không còn tồn tại.
- **FR-011**: Hệ thống MUST cho phép endpoint đăng ký và đăng nhập được truy cập không cần token.
- **FR-012**: Token MUST có thời hạn xác định (mặc định: 7 ngày kể từ lúc cấp) và sau thời hạn này không còn hiệu lực.
- **FR-013**: Token MUST mang đủ thông tin xác định user (định danh duy nhất + username) để backend không phải tra DB ở mọi request chỉ để biết người gửi là ai.
- **FR-014**: Frontend MUST có hai màn hình riêng cho đăng ký và đăng nhập, có thể chuyển qua lại bằng link rõ ràng.
- **FR-015**: Frontend MUST lưu token vào kho lưu trữ an toàn của hệ điều hành (không lưu vào file thường, không lưu vào shared preferences mặc định).
- **FR-016**: Frontend MUST tự động chuyển user về màn hình Login khi: không có token, token bị backend từ chối, hoặc user chủ động đăng xuất.
- **FR-017**: Frontend MUST tự động đưa user (đã có token hợp lệ) vào màn hình chính khi mở app, không bắt nhập lại.

### Key Entities *(include if feature involves data)*

- **User**: đại diện cho một cá nhân dùng app-chat. Mỗi user có:
  - Một định danh duy nhất, không đổi suốt vòng đời tài khoản.
  - Một username dùng để đăng nhập, duy nhất trong toàn hệ thống (so sánh không phân biệt hoa thường).
  - Một password đã được băm.
  - Một tên hiển thị (có thể trùng giữa nhiều user).
  - Thời điểm tài khoản được tạo.

- **Auth Token**: chuỗi ký tự cấp cho user sau khi đăng nhập/đăng ký, gắn liền với một User và có thời hạn. Dùng để chứng minh request đến từ user nào mà không cần gửi lại password.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Một user mới có thể hoàn tất từ lúc mở app sạch đến khi đứng ở màn hình chính (sau đăng ký) trong **dưới 30 giây** với connectivity bình thường.
- **SC-002**: Trên 95% lần đăng nhập đúng credential phải nhận được token trong **dưới 1 giây** kể từ lúc nhấn nút (bao gồm cả thời gian round-trip mạng nội bộ).
- **SC-003**: 100% các endpoint nghiệp vụ trả 401 cho request không có token hoặc token sai trong test contract; 0 case rò rỉ dữ liệu khi token bị từ chối.
- **SC-004**: Sau khi đăng nhập một lần, user mở lại app phải vào màn hình chính trong **dưới 2 giây** mà không thấy màn hình Login chớp qua.
- **SC-005**: Không có log nào của hệ thống ghi lại password gốc; kiểm tra bằng cách scan log/metrics sau một bộ test bao gồm đăng ký/đăng nhập với password đặc trưng → kết quả: 0 lần match.
- **SC-006**: Trong cùng một phiên test 100 lần đăng nhập sai liên tiếp, hệ thống không tiết lộ user nào tồn tại (thông báo lỗi và status code giống hệt nhau giữa "user không có" và "password sai").

## Assumptions

- **Stack đã ấn định**: Backend đã chọn Spring Boot, Frontend đã chọn Flutter, persistence là Postgres — đây là ràng buộc dự án, không phải lựa chọn lại trong feature này.
- **Token là JWT HS256, secret nằm trong biến môi trường**: đây là quyết định kỹ thuật đã được nêu trong mô tả. Spec không tranh luận lại; plan sẽ chi tiết hoá.
- **Mã hash password là bcrypt** (chi phí mặc định trong plan).
- **Không có quy trình "quên password"** trong feature này. Reset password là một feature tách riêng, sẽ làm sau.
- **Không có 2FA, không có email verification, không có OAuth bên thứ ba** trong v1.
- **Không rate-limit ở tầng auth** trong v1; sẽ thêm khi sang giai đoạn 5 (hardening).
- **Không có endpoint logout server-side** trong v1: logout = xoá token ở client. Vì token là JWT không trạng thái, không có backend session để huỷ.
- **Refresh token không có trong v1**. Token hết hạn → user đăng nhập lại. Có thể mở rộng ở tương lai.
- **Username chỉ là alphanumeric + underscore**, không hỗ trợ email/phone làm định danh đăng nhập trong v1.
- **Endpoint Centrifugo token đã có sẵn (`/api/test/token`)** sẽ được tích hợp vào hệ thống auth ở feature sau (đổi tên thành `/api/centrifugo/token`, lấy userId từ JWT app); feature này không sửa nó.
- **Định danh user (id)**: phần "id UUID" trong Input là gợi ý, không phải ràng buộc. Implementation thực tế dùng chuỗi `u_<12 hex chars>` (varchar(40) trong DB) để tương thích với code base hiện có. Spec chỉ yêu cầu định danh duy nhất, không đổi suốt vòng đời tài khoản — yêu cầu này được thoả mãn bằng định dạng triển khai hiện tại.
