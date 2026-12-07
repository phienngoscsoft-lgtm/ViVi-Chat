# Phase 1 — Data Model: Sticker Pack

**Feature**: 011-sticker-pack | **Date**: 2026-05-18

---

## Tổng quan

Feature thêm 2 bảng mới + 1 cột mới trên bảng `messages`. Không có bảng join (sticker không có relation many-to-many với entity khác trong v1).

```
sticker_packs (1) ──< (N) stickers
                              │
                              └─< (N) messages.sticker_id  (soft reference, không FK cứng)
```

---

## Bảng: `sticker_packs`

Một pack sticker do admin định nghĩa. User chọn pack từ thanh tab trong picker.

| Column | Type | Constraint | Note |
|---|---|---|---|
| `id` | `VARCHAR(64)` | PK | App-generated, format `sp_<random16>` |
| `slug` | `VARCHAR(64)` | UNIQUE NOT NULL | Định danh ngắn (`cuteness`, `mood`); dùng làm prefix path MinIO |
| `name` | `VARCHAR(120)` | NOT NULL | Tên hiển thị trên tab picker |
| `cover_url` | `VARCHAR(500)` | NOT NULL | URL icon hiển thị trên tab |
| `sort_order` | `INT` | NOT NULL DEFAULT 0 | Thứ tự hiển thị; ASC |
| `active` | `BOOLEAN` | NOT NULL DEFAULT true | Soft disable (Q3 clarify). False → ẩn khỏi catalog |
| `version` | `INT` | NOT NULL DEFAULT 1 | Tăng khi pack được update (cho client cache invalidation, không enforce ở v1 — chỉ informational) |
| `created_at` | `TIMESTAMPTZ` | NOT NULL DEFAULT now() | |

**Index**: `idx_sticker_packs_active_sort` (active, sort_order) — partial WHERE active = true (vì query catalog chỉ lấy active).

**Lifecycle**: chỉ admin seed/disable. KHÔNG có UI hay endpoint CRUD trong v1.

---

## Bảng: `stickers`

Một sticker thuộc 1 pack.

| Column | Type | Constraint | Note |
|---|---|---|---|
| `id` | `VARCHAR(64)` | PK | App-generated, format `st_<random16>` |
| `pack_id` | `VARCHAR(64)` | NOT NULL, FK → sticker_packs(id) | ON DELETE CASCADE (xoá pack → xoá sticker; messages.sticker_id thành dangling, xử lý qua fallback FR-015) |
| `sort_order` | `INT` | NOT NULL DEFAULT 0 | Thứ tự trong pack; ASC |
| `url` | `VARCHAR(500)` | NOT NULL | Public URL trên MinIO |
| `mime` | `VARCHAR(64)` | NOT NULL | `image/png`, `image/webp`, `image/gif` |
| `width` | `INT` | NOT NULL | Logical pixel của asset gốc |
| `height` | `INT` | NOT NULL | Logical pixel của asset gốc |
| `created_at` | `TIMESTAMPTZ` | NOT NULL DEFAULT now() | |

**Index**: `idx_stickers_pack_sort` (pack_id, sort_order) — query "lấy sticker theo pack".

**Validation rules** (server-side khi seed/upload):
- `mime` ∈ {`image/png`, `image/webp`, `image/gif`}.
- `width`, `height` ∈ [16, 1024] (sanity).
- `url` phải starts-with `app.storage.public-base-url` (chống fake URL — pattern giống 008).

**Lifecycle**: chỉ admin seed/disable. KHÔNG có UI hay endpoint CRUD trong v1.

---

## Bảng: `messages` (mở rộng)

Thêm 1 cột nullable:

| Column | Type | Constraint | Note |
|---|---|---|---|
| `sticker_id` | `VARCHAR(64)` | NULL | Soft reference (KHÔNG có FK constraint cứng). Khi `content_type = 'sticker'` → cột này NOT NULL business-rule level. |

**Tại sao soft FK (không FK cứng)**: Cho phép admin hard-delete sticker mà không cascade phá tin cũ. Tin cũ sẽ render fallback (FR-015) khi `sticker_id` không tồn tại trong bảng `stickers`.

**Validation rules (app-level, qua `DmService.send()`)**:

| Field | text | attachment_url | sticker_id | → content_type |
|---|---|---|---|---|
| text-only | not blank | null | null | `text` |
| attachment image | null/blank | not null (image/*) | null | `image` |
| attachment video | null/blank | not null (video/*) | null | `video` |
| attachment file | null/blank | not null (other) | null | `file` |
| sticker | null/blank | null | not blank | `sticker` |
| invalid (≥2 trong text/attachment/sticker) | — | — | — | reject 400 `CONFLICTING_FIELDS` |
| invalid (tất cả null) | — | — | — | reject 400 `EMPTY_MESSAGE` |

**Migration impact**: ALTER TABLE `messages` ADD COLUMN `sticker_id VARCHAR(64)`. Không index riêng (query không filter theo sticker_id; chỉ JOIN lúc serialize).

---

## Entity: `Recent Stickers` (client-only, không DB)

Cấu trúc lưu trong `shared_preferences`:

| Key | Value | Note |
|---|---|---|
| `sticker_recent_<userId>` | JSON string `[stickerId1, stickerId2, ...]` | Max 20 entries; ordered theo thời gian gửi giảm dần (most recent first); FIFO trim |

**Operations**:
- `load(userId)` → `List<String>` từ JSON. Empty nếu không có key hoặc decode lỗi.
- `recordSend(userId, stickerId)` → prepend ID, dedupe, trim cuối nếu >20, persist.
- `filterAlive(userId, aliveIds)` → giữ lại ID có trong `aliveIds` (set từ API catalog), persist (chống stale).

**Lifecycle**: Chỉ tồn tại trên thiết bị. Khi logout/clear cache → mất. Không sync server (Out of Scope).

---

## Quan hệ tổng kết

```
sticker_packs (admin seed/disable)
  └─< stickers (asset PNG/WebP/GIF)
       └─< messages.sticker_id (soft ref, fallback nếu missing)
```

Cross-cutting reuse từ feature 003:
- `message_reactions(message_id)` → sticker message có thể react.
- `message_bookmarks(message_id)` → sticker message có thể bookmark.
- `messages.replied_to_id` → sticker có thể được reply.
- `messages.recalled_at` → sticker có thể recall (bubble đổi placeholder).
- `messages_hidden_for_me(message_id)` → sticker có thể hide-for-me.
- Forward (003): sticker message có thể forward (server copy đúng sticker_id sang message mới).

---

## Migration SQL (V12)

```sql
-- V12__sticker_packs_and_messages_sticker_ref.sql
-- Feature 011 — Sticker Pack

CREATE TABLE sticker_packs (
    id           VARCHAR(64) PRIMARY KEY,
    slug         VARCHAR(64) UNIQUE NOT NULL,
    name         VARCHAR(120) NOT NULL,
    cover_url    VARCHAR(500) NOT NULL,
    sort_order   INT NOT NULL DEFAULT 0,
    active       BOOLEAN NOT NULL DEFAULT true,
    version      INT NOT NULL DEFAULT 1,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_sticker_packs_active_sort
    ON sticker_packs(sort_order)
    WHERE active = true;

CREATE TABLE stickers (
    id           VARCHAR(64) PRIMARY KEY,
    pack_id      VARCHAR(64) NOT NULL
                   REFERENCES sticker_packs(id) ON DELETE CASCADE,
    sort_order   INT NOT NULL DEFAULT 0,
    url          VARCHAR(500) NOT NULL,
    mime         VARCHAR(64) NOT NULL,
    width        INT NOT NULL,
    height       INT NOT NULL,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_stickers_pack_sort
    ON stickers(pack_id, sort_order);

ALTER TABLE messages
    ADD COLUMN sticker_id VARCHAR(64);

-- Note: messages.sticker_id KHÔNG có FK constraint để cho phép admin hard-delete
-- sticker mà không cascade ảnh hưởng tin cũ. Tin cũ render fallback (FR-015).
```

---

## Notes cho implementation

- Seed insert dùng `INSERT INTO ... ON CONFLICT (id) DO NOTHING` để script idempotent (R2).
- ID prefix (`sp_`, `st_`) — convention từ codebase hiện tại (`m_`, `c_` cho message/conversation).
- `cover_url` cho pack có thể trỏ thẳng tới sticker đầu trong pack (đơn giản); không cần asset riêng cho cover trong v1.
