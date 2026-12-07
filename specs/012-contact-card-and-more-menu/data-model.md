# Phase 1 — Data Model: Contact Card & More Menu

**Feature**: 012-contact-card-and-more-menu | **Date**: 2026-05-19

---

## Tổng quan

Feature thêm 4 cột nullable trên bảng `messages` (denormalized snapshot). Không có bảng mới.

```
messages (extended)
  ├─ content_type = 'contact' → các cột contact_* NOT NULL business-rule
  └─ Snapshot tại send-time, KHÔNG FK cứng tới users
```

---

## Bảng: `messages` (mở rộng)

Thêm 4 cột nullable cho contact card:

| Column | Type | Constraint | Note |
|---|---|---|---|
| `contact_user_id` | `VARCHAR(40)` | NULL | ID user được snapshot. KHÔNG FK cứng — cho phép user bị xoá, tin cũ vẫn render. |
| `contact_username` | `VARCHAR(120)` | NULL | Snapshot `@username` tại send-time. |
| `contact_display_name` | `VARCHAR(255)` | NULL | Snapshot display name tại send-time. |
| `contact_avatar_url` | `VARCHAR(500)` | NULL | Snapshot avatar URL nếu user có (hiện app chưa upload avatar → thường null). |

**Validation rules (app-level qua `DmService.send()`)**:

| Field | text | attachment | sticker_id | contact_user_id | → content_type |
|---|---|---|---|---|---|
| text-only | not blank | null | null | null | `text` |
| attachment image | null/blank | not null (image/*) | null | null | `image` |
| attachment video | null/blank | not null (video/*) | null | null | `video` |
| attachment file | null/blank | not null (other) | null | null | `file` |
| sticker | null/blank | null | not blank | null | `sticker` |
| **contact** | null/blank | null | null | not blank | **`contact`** |
| invalid (≥2 trong text/attachment/sticker/contact) | — | — | — | — | reject 400 `CONFLICTING_FIELDS` |
| invalid (tất cả null) | — | — | — | — | reject 400 `EMPTY_MESSAGE` |

**Migration impact**: ALTER TABLE `messages` ADD 4 COLUMN. KHÔNG có index riêng — câu query history không filter theo contact_user_id; validate khi send dùng `UserRepository.findById(contact_user_id)` (đã có PK index trên users).

**Tại sao KHÔNG FK cứng `contact_user_id` → `users.id`**: Cho phép admin / user tự xoá account mà không cascade phá tin contact cũ. Tin cũ vẫn render snapshot info (đồng nhất với cách 011 soft-FK sticker_id).

---

## Entity: `ContactRef` (DTO record)

Backend Java:
```java
public record ContactRef(
    String userId,
    String username,
    String displayName,
    String avatarUrl  // nullable
) {}
```

Frontend Dart:
```dart
class ContactRef {
  final String userId;
  final String username;
  final String displayName;
  final String? avatarUrl;
  ...
}
```

**Validation FE** (defense-in-depth):
- `userId` not blank
- `username` not blank
- `displayName` not blank
- `avatarUrl` optional

---

## Quan hệ tổng kết

```
users (R) ── (soft FK, no constraint) ──< messages.contact_user_id
                                             │
                                             ├─ contact_username (snapshot)
                                             ├─ contact_display_name (snapshot)
                                             └─ contact_avatar_url (snapshot)
```

Cross-cutting reuse từ feature 003 (giống sticker 011):
- `message_reactions(message_id)` → contact message có thể react.
- `message_bookmarks(message_id)` → contact message có thể bookmark.
- `messages.replied_to_id` → contact có thể được reply.
- `messages.recalled_at` → contact có thể recall (bubble đổi placeholder, 4 cột contact_* không lộ).
- `messages_hidden_for_me(message_id)` → contact có thể hide-for-me.
- Forward (003): contact message có thể forward (server copy 4 cột contact_* sang message mới).

---

## Migration SQL (V13)

```sql
-- V13__messages_contact_ref.sql
-- Feature 012 — Contact Card

-- Soft FK pattern (KHÔNG constraint): cho phép user bị xoá, tin contact cũ
-- vẫn render snapshot info. Đồng nhất với cách messages.sticker_id (V12).
ALTER TABLE messages
    ADD COLUMN contact_user_id VARCHAR(40),
    ADD COLUMN contact_username VARCHAR(120),
    ADD COLUMN contact_display_name VARCHAR(255),
    ADD COLUMN contact_avatar_url VARCHAR(500);
```

---

## Notes cho implementation

- Schema design đồng nhất với pattern `attachment_*` của 008 và `sticker_id` của 011 — dễ đoán cho dev mới.
- 4 cột chứa snapshot là approach denormalized chấp nhận được vì:
  - Privacy (không live re-fetch khi user đổi tên).
  - Performance (không JOIN khi serialize).
  - Hỗ trợ scenario user bị xoá (tin cũ vẫn render).
- KHÔNG cần migration cho 010 (mention-and-quick-reply) đã revert — schema không bị ảnh hưởng.
