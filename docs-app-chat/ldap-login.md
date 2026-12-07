# Đăng nhập bằng LDAP / Active Directory (feature 041)

Cho nhân viên đăng nhập app bằng tài khoản công ty (tên + mật khẩu domain) ngay trên màn đăng nhập hiện có.
Không cần admin tạo tài khoản trước: lần đầu đăng nhập thành công, máy chủ tự tạo tài khoản chat và điền
tên hiển thị, email, phòng ban, chức danh từ danh bạ.

Spec: [specs/041-ldap-login/spec.md](../specs/041-ldap-login/spec.md).

## Cách hoạt động

1. Người dùng gõ tên + mật khẩu.
2. Nếu tên đó là tài khoản **nội bộ** (`LOCAL`, vd `admin`) → kiểm mật khẩu nội bộ như trước. Danh bạ không bao giờ được hỏi.
3. Ngược lại, máy chủ chat:
   - bind vào danh bạ bằng **tài khoản dịch vụ**,
   - tìm người dùng theo `USER_SEARCH_FILTER` (tên đã được escape),
   - bind lại bằng DN của người đó với mật khẩu họ gõ,
   - nếu có `ALLOWED_GROUP_DN`: kiểm người đó có trong nhóm (thuộc tính `memberOf`).
4. Thành công lần đầu → tạo tài khoản nguồn `LDAP` (tính vào số người dùng của license).

Tài khoản `LDAP` không đổi được mật khẩu trong app, admin cũng không đặt lại được — đổi ở hệ thống của công ty.

## Cấu hình

Đặt trong `.env` của máy chủ rồi khởi động lại backend.

| Biến | Bắt buộc | Mặc định | Ghi chú |
|---|---|---|---|
| `APP_AUTH_LDAP_ENABLED` | | `false` | `true` để bật |
| `APP_AUTH_LDAP_URL` | ✔ | | `ldaps://host:636` hoặc `ldap://host:389` |
| `APP_AUTH_LDAP_START_TLS` | | `false` | nâng `ldap://` lên TLS |
| `APP_AUTH_LDAP_BIND_DN` | | | tài khoản dịch vụ; trống = tìm ẩn danh |
| `APP_AUTH_LDAP_BIND_PASSWORD` | | | |
| `APP_AUTH_LDAP_USER_SEARCH_BASE` | ✔ | | nhánh chứa nhân viên |
| `APP_AUTH_LDAP_USER_SEARCH_FILTER` | | `(uid={0})` | phải chứa `{0}` |
| `APP_AUTH_LDAP_DISPLAY_NAME_ATTRIBUTE` | | `displayName` | |
| `APP_AUTH_LDAP_EMAIL_ATTRIBUTE` | | `mail` | |
| `APP_AUTH_LDAP_DEPARTMENT_ATTRIBUTE` | | `department` | |
| `APP_AUTH_LDAP_JOB_TITLE_ATTRIBUTE` | | `title` | |
| `APP_AUTH_LDAP_GROUP_MEMBERSHIP_ATTRIBUTE` | | `memberOf` | |
| `APP_AUTH_LDAP_ALLOWED_GROUP_DN` | | | trống = ai trong search base cũng vào được |
| `APP_AUTH_LDAP_CONNECT_TIMEOUT` / `READ_TIMEOUT` | | `5s` | |

Bật mà thiếu `URL` hoặc `USER_SEARCH_BASE`, hoặc filter không có `{0}` → backend **không khởi động** và báo rõ khoá nào sai.

### Active Directory

```env
APP_AUTH_LDAP_ENABLED=true
APP_AUTH_LDAP_URL=ldaps://dc01.congty.local:636
APP_AUTH_LDAP_BIND_DN=CN=svc-chat,OU=Service Accounts,DC=congty,DC=local
APP_AUTH_LDAP_BIND_PASSWORD=<mật khẩu tài khoản dịch vụ>
APP_AUTH_LDAP_USER_SEARCH_BASE=OU=Staff,DC=congty,DC=local
APP_AUTH_LDAP_USER_SEARCH_FILTER=(&(objectClass=user)(sAMAccountName={0}))
APP_AUTH_LDAP_ALLOWED_GROUP_DN=CN=Chat Users,OU=Groups,DC=congty,DC=local
```

Tài khoản dịch vụ chỉ cần quyền đọc (một user domain thường là đủ), đặt mật khẩu không hết hạn.

### OpenLDAP

```env
APP_AUTH_LDAP_ENABLED=true
APP_AUTH_LDAP_URL=ldap://ldap.congty.local:389
APP_AUTH_LDAP_START_TLS=true
APP_AUTH_LDAP_BIND_DN=cn=svc-chat,dc=congty,dc=local
APP_AUTH_LDAP_BIND_PASSWORD=<mật khẩu>
APP_AUTH_LDAP_USER_SEARCH_BASE=ou=people,dc=congty,dc=local
APP_AUTH_LDAP_USER_SEARCH_FILTER=(uid={0})
APP_AUTH_LDAP_DISPLAY_NAME_ATTRIBUTE=cn
```

Lọc theo nhóm cần overlay `memberof` (OpenLDAP mặc định không sinh `memberOf`).

### Chứng chỉ LDAPS / StartTLS

Backend kiểm chứng chỉ máy chủ danh bạ theo truststore của Java và kiểm tên máy khớp chứng chỉ. Không có tuỳ chọn bỏ qua.
Với CA nội bộ của công ty, import vào truststore của image backend:

```bash
keytool -importcert -alias congty-ca -file ca.crt -keystore "$JAVA_HOME/lib/security/cacerts" -storepass changeit -noprompt
```

## Xử lý sự cố

| Người dùng thấy | Nguyên nhân thường gặp |
|---|---|
| "Không kết nối được máy chủ xác thực của công ty" (503) | sai URL/cổng, firewall, chứng chỉ không tin cậy, tài khoản dịch vụ sai mật khẩu hoặc hết hạn — xem log backend dòng `Không xác thực được qua LDAP` (có `resultCode`) |
| "Tài khoản chưa được cấp quyền dùng ứng dụng" (403) | người dùng không nằm trong `ALLOWED_GROUP_DN` (kiểm thuộc tính `memberOf`) |
| "Sai tên đăng nhập hoặc mật khẩu" (401) | sai mật khẩu; filter không khớp (vd dùng `uid` cho AD); `USER_SEARCH_BASE` không chứa người đó; tên khớp hơn một người |
| Admin nội bộ không vào được | không liên quan LDAP — tài khoản LOCAL luôn dùng mật khẩu nội bộ |

## Giới hạn v1

- Không ánh xạ nhóm danh bạ → quyền admin (cấp quyền admin trong màn quản trị).
- Không đồng bộ hồ sơ sau lần tạo đầu; không tự khoá khi tài khoản bị vô hiệu trong AD — admin khoá trong app nếu cần ngắt ngay.
- Liên kết theo tên đăng nhập: đổi tên trong danh bạ sẽ thành tài khoản chat mới.
- Chưa có SSO (SAML/OIDC).
