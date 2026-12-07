# Research: Đăng nhập bằng LDAP / Active Directory

## R1. Thư viện client LDAP

- **Decision**: UnboundID LDAP SDK (`com.unboundid:unboundid-ldapsdk`), version theo Spring Boot BOM.
- **Rationale**: một thư viện cho cả client lẫn `InMemoryDirectoryServer` để test thật mà không cần Docker; API đồng bộ, đơn giản; có `Filter.create(...)`/`Filter.encodeValue` để escape; hỗ trợ LDAPS và StartTLS.
- **Alternatives**: Spring LDAP (`LdapTemplate`) — thêm lớp trừu tượng và kéo thêm phụ thuộc, test vẫn cần máy chủ nhúng; JNDI thuần — API cũ, escape thủ công dễ sai; Spring Security LDAP — trái ràng buộc "không bật full Spring Security".

## R2. Luồng xác thực

- **Decision**: search-then-bind. Bind bằng tài khoản dịch vụ → search `user-search-base` với filter `user-search-filter` (thay `{0}` bằng username đã escape), giới hạn 2 kết quả → đúng 1 → bind lại bằng DN + mật khẩu người dùng trên cùng kết nối → đọc thuộc tính từ entry đã search.
- **Rationale**: chạy được với cả AD (`sAMAccountName`) và OpenLDAP (`uid`) mà không cần đoán cấu trúc DN; nhận được thuộc tính hồ sơ và `memberOf` ngay lượt search.
- **Alternatives**: direct bind bằng mẫu DN (`uid={0},ou=people,...`) — không dùng được cho AD có nhiều OU; AD UPN bind (`user@domain`) — không lấy được thuộc tính nếu không search thêm.

## R3. Chống injection và anonymous bind

- **Decision**: escape bằng `Filter.encodeValue(username)` trước khi thay vào mẫu; từ chối password rỗng/null ở đầu hàm (trước khi mở kết nối); `SimpleBindRequest` với mật khẩu rỗng cũng bị UnboundID từ chối mặc định, nhưng vẫn chặn ở tầng ta để không phụ thuộc cấu hình.
- **Rationale**: RFC 4513 cho phép "unauthenticated bind" (DN + mật khẩu rỗng) trả thành công — lỗ hổng kinh điển.

## R4. Phân loại lỗi

- **Decision**:
  - `ResultCode.INVALID_CREDENTIALS` khi bind người dùng → `InvalidCredentials`.
  - Search 0 hoặc ≥2 kết quả → `InvalidCredentials`.
  - Lỗi kết nối, timeout, hoặc bind tài khoản dịch vụ thất bại → `Unavailable` (log WARN kèm mã kết quả, không kèm mật khẩu).
  - Có `allowed-group-dn` và DN nhóm không nằm trong `memberOf` (so không phân biệt hoa thường, chuẩn hoá DN) → `NotInAllowedGroup`.
- **Rationale**: tách rõ lỗi của người dùng (401) với lỗi hạ tầng (503) để admin biết sửa đâu, mà vẫn giữ 401 đồng nhất cho "không tồn tại" và "sai mật khẩu".

## R5. Liên kết tài khoản và tạo JIT

- **Decision**: liên kết theo `username` (đã unique không phân biệt hoa thường). Tạo user nguồn `LDAP` với `password_hash = "!LDAP"` (không phải chuỗi BCrypt nên `matches` luôn false). Race hai lượt đăng nhập đầu cùng lúc: bắt `UsernameTakenException` rồi đọc lại user.
- **Rationale**: đơn giản, tương thích dữ liệu hiện có. Dùng username trả về từ danh bạ? — không: dùng username người dùng gõ (đã khớp filter) để tránh trường hợp thuộc tính khác hoa thường gây tài khoản đôi; lưu dạng chữ thường hoá? — không đổi hành vi hiện tại (lưu như nhập, so không phân biệt hoa thường).
- **Alternatives**: liên kết theo `objectGUID`/`entryUUID` — bền khi đổi tên nhưng cần cột mới và xử lý nhị phân; để sau.

## R6. Tài khoản LOCAL trùng tên

- **Decision**: nếu user tồn tại với nguồn `LOCAL` → luôn đi luồng BCrypt, không thử LDAP.
- **Rationale**: chống chiếm tài khoản admin bởi người kiểm soát danh bạ; admin vẫn vào được khi danh bạ hỏng.

## R7. Timeout

- **Decision**: `LDAPConnectionOptions.setConnectTimeoutMillis(connectTimeout)` và `setResponseTimeoutMillis(readTimeout)`, mặc định 5s mỗi cái.

## R8. Thứ tự kiểm tra khoá tài khoản và nhóm

- **Decision**: xác minh mật khẩu → kiểm nhóm → tìm/tạo user → kiểm `ACCOUNT_DEACTIVATED`. Người ngoài nhóm không bao giờ được tạo tài khoản (không tốn suất license).
