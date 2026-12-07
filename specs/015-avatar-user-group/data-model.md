# Data Model — Avatar cho User & Group

**Feature**: 015-avatar-user-group · **Date**: 2026-05-22

## Bảng mới

### `user_avatars`

| Cột | Kiểu | Constraint | Ghi chú |
|---|---|---|---|
| `id` | UUID | PK, default `gen_random_uuid()` | |
| `user_id` | UUID | FK `users(id)` ON DELETE CASCADE | |
| `base_key` | TEXT | NOT NULL, UNIQUE | UUID-string; là phần path random trong object key. Mỗi version avatar có `base_key` riêng → URL khác → cache busting. |
| `mime` | TEXT | NOT NULL, CHECK (`mime IN ('image/jpeg','image/png','image/webp')`) | |
| `created_at` | TIMESTAMPTZ | NOT NULL, default `now()` | |
| `deleted_at` | TIMESTAMPTZ | NULL | NULL = avatar đang hiện hành. NOT NULL = đã trashed, chờ GC. |

**Index**:
- `idx_user_avatars_user_active` — UNIQUE partial: `(user_id) WHERE deleted_at IS NULL` → đảm bảo mỗi user có tối đa 1 avatar active.
- `idx_user_avatars_gc` — partial: `(deleted_at)` WHERE deleted_at IS NOT NULL → tăng tốc GC scan.

### `room_avatars`

| Cột | Kiểu | Constraint | Ghi chú |
|---|---|---|---|
| `id` | UUID | PK, default `gen_random_uuid()` | |
| `room_id` | UUID | FK `rooms(id)` ON DELETE CASCADE | |
| `base_key` | TEXT | NOT NULL, UNIQUE | |
| `mime` | TEXT | NOT NULL, CHECK (`mime IN ('image/jpeg','image/png','image/webp')`) | |
| `created_at` | TIMESTAMPTZ | NOT NULL, default `now()` | |
| `deleted_at` | TIMESTAMPTZ | NULL | |

**Index**:
- `idx_room_avatars_room_active` — UNIQUE partial: `(room_id) WHERE deleted_at IS NULL`.
- `idx_room_avatars_gc` — partial: `(deleted_at)` WHERE deleted_at IS NOT NULL.

> Bảng `rooms` và `users` đã tồn tại từ feature 001 và 014 — feature này chỉ thêm bảng phụ, không thay đổi schema users/rooms.

## Object key trong MinIO

Bucket: `avatars` (public-read).

Key pattern:
```
avatars/{scope}/{base_key}/{size}.{ext}
```
- `scope` ∈ `user`, `room`.
- `base_key`: chuỗi UUID lưu ở DB (cùng giá trị cột `base_key`).
- `size` ∈ `64`, `128`, `256`, `512`.
- `ext` map từ `mime`:
  - `image/jpeg` → `jpg`
  - `image/png`  → `png`
  - `image/webp` → `webp`

Ví dụ:
```
avatars/user/3b62…/64.jpg
avatars/user/3b62…/128.jpg
avatars/user/3b62…/256.jpg
avatars/user/3b62…/512.jpg
```

`Content-Type` set khi `PutObject` = `mime`. `Cache-Control: public, max-age=31536000, immutable`.

## State transitions

```
            ┌──────────────────────────────────────────┐
            │           (no avatar — initial)          │
            └────────────────────┬─────────────────────┘
                                 │ upload
                                 ▼
            ┌──────────────────────────────────────────┐
            │  active  (deleted_at IS NULL)            │
            └────────────────────┬─────────────────────┘
                  │  user upload mới                   │ user delete
                  │  (cũ → trashed, mới → active)      │ (cũ → trashed)
                  ▼                                    ▼
            ┌──────────────────────────────────────────┐
            │  trashed (deleted_at = now())            │
            └────────────────────┬─────────────────────┘
                                 │ GC job (deleted_at < now - grace)
                                 ▼
                       (DB row xoá vật lý + object S3 xoá)
```

**Invariant**: với mỗi `user_id` / `room_id`, tồn tại tối đa 1 row có `deleted_at IS NULL` (đảm bảo bằng partial unique index).

## DTO

### `AvatarDto` (REST response)

```json
{
  "smallUrl":  "http://.../avatars/user/3b62…/64.jpg",
  "mediumUrl": "http://.../avatars/user/3b62…/128.jpg",
  "largeUrl":  "http://.../avatars/user/3b62…/256.jpg",
  "xlargeUrl": "http://.../avatars/user/3b62…/512.jpg"
}
```

Hoặc `null` khi entity không có avatar active.

### Tích hợp vào DTO hiện có

- `UserDto` (response `/api/me`, `/api/users/{id}`): thêm field `avatar: AvatarDto | null`.
- `RoomDto` (response `/api/rooms/{id}`, danh sách hội thoại): thêm `avatar: AvatarDto | null`.
- `RoomMemberDto` (response `/api/rooms/{id}/members`): mỗi member kèm `user.avatar`.
- `ConversationListItemDto` (response `/api/conversations`):
  - Với DM: `avatar` = avatar của user đối phương.
  - Với room: `avatar` = avatar của room.

## Realtime event payload

Centrifugo channel (existing namespace):
- Kênh user `user#<userId>`: nhận avatar user-updated (cho cả chính mình + những user khác đang quan sát mình).
- Kênh room `room#<roomId>`: nhận avatar room-updated.

Event body:
```json
{
  "type": "avatar_updated",
  "subject": "user",            // hoặc "room"
  "id": "<uuid của user/room>",
  "avatar": { ... AvatarDto ... }  // null khi xoá
}
```

Client xử lý: tìm mọi widget đang hiển thị id đó, swap URL.

## Quan hệ với schema hiện có

```
users (id)  1 ─── 0..1 ─►  user_avatars (user_id, active row)
rooms (id)  1 ─── 0..1 ─►  room_avatars (room_id, active row)
users (id)  1 ─── 0..N ─►  user_avatars  (toàn bộ rows — bao gồm trashed chờ GC)
rooms (id)  1 ─── 0..N ─►  room_avatars
```

ON DELETE CASCADE: khi user/room bị xoá, các avatar liên quan bị xoá row DB. GC job sẽ vẫn cần xoá object trên storage — vì cascade chỉ xoá DB. Giải pháp: GC job query trước khi delete vật lý → đọc base_key → xoá object. Khi user/room bị xoá cascade, các base_key bị mất luôn → cần job riêng `OrphanedObjectGcJob` (Phase 2 future). Trong scope feature này, ON DELETE giữ là CASCADE (đơn giản), object đứt khỏi DB → MinIO lifecycle rule có thể đảm trách dọn sau, hoặc thêm soft-delete sau. Document rõ trade-off này.

Quyết định scope feature 015: ON DELETE CASCADE (đơn giản); chấp nhận edge case "object lẻ trong bucket khi user bị xoá hẳn" — tần suất rất hiếm vì xoá tài khoản không phải hành vi phổ biến.
