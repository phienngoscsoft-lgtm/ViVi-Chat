# Contract: thay đổi API cho đăng nhập LDAP

Không thêm endpoint. Thay đổi hành vi và dữ liệu của các endpoint sẵn có.

## `POST /api/auth/login`

Request không đổi: `{ "username": "...", "password": "..." }`.

| Tình huống | Status | `error` code | Ghi chú |
|---|---|---|---|
| Đăng nhập thành công (LOCAL hoặc LDAP) | 200 | — | body như cũ; `user.authSource` mới |
| Sai mật khẩu / không tồn tại / mật khẩu rỗng / nhiều kết quả | 401 | như hiện tại (`UNAUTHORIZED`), message `Invalid credentials` | đồng nhất mọi nhánh |
| Đúng mật khẩu nhưng ngoài `allowed-group-dn` | 403 | `LDAP_ACCESS_DENIED` | |
| Máy chủ LDAP lỗi / timeout / tài khoản dịch vụ sai | 503 | `LDAP_UNAVAILABLE` | |
| Tài khoản bị admin khoá | 403 | `ACCOUNT_DEACTIVATED` | như cũ |
| Tạo mới nhưng hết suất license | như khi admin tạo user vượt license | như hiện tại | |

## `POST /api/auth/change-password` (và endpoint đổi mật khẩu bắt buộc)

Người dùng `LDAP` → `400 PASSWORD_MANAGED_BY_LDAP`.

## Admin: đặt lại mật khẩu / mở khoá kèm mật khẩu mới

Mục tiêu `LDAP` → `400 PASSWORD_MANAGED_BY_LDAP`. Mở khoá không kèm mật khẩu mới vẫn được.

## `UserDto` (mọi nơi trả user: `/api/me`, login, danh sách admin…)

Thêm `"authSource": "LOCAL" | "LDAP"`.

## Cấu hình máy chủ (`app.auth.ldap.*` / env)

| Khoá | Env | Mặc định |
|---|---|---|
| `enabled` | `APP_AUTH_LDAP_ENABLED` | `false` |
| `url` | `APP_AUTH_LDAP_URL` | — (vd `ldaps://dc01.congty.local:636`) |
| `start-tls` | `APP_AUTH_LDAP_START_TLS` | `false` |
| `bind-dn` | `APP_AUTH_LDAP_BIND_DN` | — |
| `bind-password` | `APP_AUTH_LDAP_BIND_PASSWORD` | — |
| `user-search-base` | `APP_AUTH_LDAP_USER_SEARCH_BASE` | — |
| `user-search-filter` | `APP_AUTH_LDAP_USER_SEARCH_FILTER` | `(uid={0})` |
| `display-name-attribute` | `APP_AUTH_LDAP_DISPLAY_NAME_ATTRIBUTE` | `displayName` |
| `email-attribute` | `APP_AUTH_LDAP_EMAIL_ATTRIBUTE` | `mail` |
| `department-attribute` | `APP_AUTH_LDAP_DEPARTMENT_ATTRIBUTE` | `department` |
| `job-title-attribute` | `APP_AUTH_LDAP_JOB_TITLE_ATTRIBUTE` | `title` |
| `group-membership-attribute` | `APP_AUTH_LDAP_GROUP_MEMBERSHIP_ATTRIBUTE` | `memberOf` |
| `allowed-group-dn` | `APP_AUTH_LDAP_ALLOWED_GROUP_DN` | rỗng = mọi người trong search base |
| `connect-timeout` | `APP_AUTH_LDAP_CONNECT_TIMEOUT` | `5s` |
| `read-timeout` | `APP_AUTH_LDAP_READ_TIMEOUT` | `5s` |
