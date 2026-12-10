# Contract — Nhật ký kiểm toán (bổ sung của 048)

Endpoint không đổi hình dạng: `GET /api/audit-events` (feature 042). Thay đổi là **dòng mới được ghi**
và giá trị mới của tham số lọc `action`.

## Giá trị `action` mới

`AUDIT_LOG_VIEWED`, `APP_RELEASE_PUBLISHED`, `ADMIN_ACCESS_DENIED` — lọc được bằng
`GET /api/audit-events?action=<giá trị>`.

## Hành vi

| Tình huống | Phản hồi HTTP (không đổi) | Dòng nhật ký mới |
|---|---|---|
| Admin gọi `GET /api/audit-events?...` thành công | 200 | `AUDIT_LOG_VIEWED`, SUCCESS, actor = admin, detail = tóm tắt bộ lọc |
| Admin gọi `POST /api/app/releases` thành công | 200 | `APP_RELEASE_PUBLISHED`, SUCCESS, detail = nền tảng, phiên bản, versionCode, minSupported, đường tải |
| `POST /api/app/releases` trùng versionCode (409) | 409 | không ghi `APP_RELEASE_PUBLISHED` |
| Người dùng thường gọi bất kỳ thao tác quản trị (`/api/audit-events`, `/api/users` quản trị, `/api/app/releases`, xuất/xoá dữ liệu, đặt lại 2FA) | 403 `FORBIDDEN` | `ADMIN_ACCESS_DENIED`, FAILURE, actor = người gọi, detail = `METHOD /path` |
| Gọi thao tác quản trị không có token | 401 | không ghi |
| `PUT`/`PATCH`/`DELETE /api/audit-events[/…]` | 405 hoặc 404 | không có đường sửa/xoá (FR-020) |

## Ràng buộc nội dung (FR-019)

`detail` không bao giờ chứa mật khẩu, token, khoá, query string có token, hay nội dung tin nhắn. Đường dẫn
trong `ADMIN_ACCESS_DENIED` là `request.getRequestURI()` (không kèm query string).

## Thông điệp lỗi

`POST /api/app/releases` bởi người không phải admin trả cùng thông điệp chung của `AdminAccessGuard`
("Chỉ tài khoản quản trị mới có quyền thực hiện hành động này.") — gom ba bản kiểm quyền về một.
