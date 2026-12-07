# Phase 1 — Data Model

**Feature**: 001-user-auth

## Entities

### User

Đại diện một cá nhân dùng app-chat.

| Field | Type | Constraints | Notes |
|-------|------|-------------|-------|
| `id` | `varchar(40)` | PK, NOT NULL, format `u_<12 hex chars>` | Sinh server-side khi register. Giữ nguyên trong toàn bộ vòng đời. |
| `username` | `varchar(64)` | UNIQUE (case-insensitive qua `LOWER(username)` index), NOT NULL, 3-32 ký tự `[a-zA-Z0-9_]` | Lưu nguyên hoa-thường người dùng nhập. So sánh phải dùng `LOWER`. |
| `password_hash` | `varchar(255)` | NOT NULL | BCrypt format `$2a$<cost>$<22-salt><31-hash>`. KHÔNG được null hoặc empty. |
| `display_name` | `varchar(128)` | NOT NULL | Không unique. Có thể chứa unicode, dấu cách. Nếu user không nhập, dùng `username` làm display_name. |
| `avatar_url` | `varchar(512)` | NULL OK | Out-of-scope của feature 001 — để dành. |
| `created_at` | `timestamptz` | NOT NULL, default `now()` | UTC. |
| `updated_at` | `timestamptz` | NULL OK | Cập nhật khi đổi display_name/password (feature sau). |

**Index**:
- `idx_users_username_lower ON users (LOWER(username))` — phục vụ lookup case-insensitive trong `findByUsername` và uniqueness check.

**Lifecycle**:
- **CREATE**: `POST /api/auth/register` → INSERT 1 row.
- **READ**: `GET /api/me` → SELECT by id (từ JWT subject).
- **UPDATE**: chưa hỗ trợ trong v1 (feature "đổi mật khẩu / đổi display_name" tách riêng).
- **DELETE**: chưa hỗ trợ trong v1.

**Invariants**:
- `LOWER(username)` là unique trong toàn bảng.
- `password_hash` không bao giờ trùng `password` gốc.
- `created_at` không bao giờ NULL hoặc tương lai.

### Auth Token (transient — không lưu DB)

Đại diện 1 phiên đăng nhập đã được cấp.

| Property | Value |
|----------|-------|
| `alg` | HS256 |
| `typ` | JWT |
| `sub` (subject) | `user.id` (string format `u_<12hex>`) |
| `u` (custom claim) | `user.username` (snapshot, không tra DB ở mỗi request) |
| `iat` | Unix timestamp lúc cấp |
| `exp` | `iat + APP_JWT_TTL_MINUTES * 60` (mặc định 7 ngày) |
| Signature | HMAC-SHA256 với secret từ env `APP_JWT_SECRET` |

**Không có claim**: `email`, `displayName`, `roles` — không cần ở v1.

**Lifecycle**:
- **ISSUE**: ngay sau register thành công hoặc login thành công.
- **VERIFY**: mỗi request có header `Authorization: Bearer <token>` được `AuthFilter` parse + verify signature + check exp.
- **REVOKE**: không hỗ trợ server-side trong v1 (xem Assumptions trong spec). Logout = client xoá token khỏi storage.

## Relationships

```
User 1 ─── 0..* AuthToken (transient, không persist)
```

Token KHÔNG có bảng riêng — chỉ tồn tại ở client (storage) và đường mạng.

## Migration impact

- Migration `V1__init.sql` đã tạo bảng `users` với schema khớp yêu cầu trên — **không cần migration mới**.
- Nếu sau audit phát hiện thiếu constraint nào (ví dụ `NOT NULL` cho cột nào đó), thêm `V2__user_constraints.sql` — task riêng trong tasks.md.

## Data invariants được verify bằng test

- Integration test: insert 2 user `Alice`/`alice` → request thứ hai phải 409 (uniqueness case-insensitive).
- Unit test repository: `findByUsername("ALICE")` tìm thấy record được insert với `Alice`.
- Contract test: response của `/api/me` chỉ chứa `{id, username, displayName, createdAt}` — KHÔNG chứa `passwordHash`.
