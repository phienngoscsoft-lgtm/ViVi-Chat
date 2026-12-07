# Data Model: Đăng nhập bằng LDAP

## Bảng `users` — thêm cột

| Cột | Kiểu | Ràng buộc | Ý nghĩa |
|---|---|---|---|
| `auth_source` | `VARCHAR(16)` | `NOT NULL DEFAULT 'LOCAL'`, `CHECK (auth_source IN ('LOCAL','LDAP'))` | Nguồn xác thực của tài khoản |

Migration `V83__user_auth_source.sql`. Mọi bản ghi hiện có nhận `LOCAL` qua giá trị mặc định.

Tài khoản `LDAP`: `password_hash = '!LDAP'` (không phải BCrypt → không bao giờ khớp), `must_change_password = false`.

## Enum `AuthSource` (backend + frontend)

- `LOCAL` — mật khẩu BCrypt trong `users.password_hash`. Gồm tài khoản đăng ký, admin tạo, admin khởi tạo.
- `LDAP` — mật khẩu nằm ở danh bạ công ty. Tạo tự động ở lần đăng nhập đầu.

Không có chuyển trạng thái giữa hai nguồn ở v1.

## `LdapIdentity` (bộ nhớ, không lưu)

| Trường | Nguồn thuộc tính (cấu hình) | Ghi chú |
|---|---|---|
| `dn` | DN của entry | chỉ dùng trong lượt đăng nhập |
| `displayName` | `display-name-attribute` (mặc định `displayName`) | thiếu/trống → dùng username |
| `email` | `email-attribute` (mặc định `mail`) | nullable |
| `department` | `department-attribute` (mặc định `department`) | nullable |
| `jobTitle` | `job-title-attribute` (mặc định `title`) | nullable |
| `groups` | `group-membership-attribute` (mặc định `memberOf`) | dùng kiểm `allowed-group-dn` |

## `UserDto` — thêm trường

`authSource: "LOCAL" | "LDAP"`.
