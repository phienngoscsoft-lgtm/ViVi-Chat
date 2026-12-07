# Data Model: DM Conversations & User Discovery (Feature 002)

**Date**: 2026-05-16 | **Status**: Phase 1 complete

Feature này **không thêm bảng mới** và không thay đổi schema. Tài liệu này mô tả:
- (A) **Read models / DTOs** — các record/class tạo mới ở backend để serialize sang JSON.
- (B) **Truy vấn** — input/output của 2 query mới + 1 query verify (idempotency).
- (C) **Frontend models** — class Dart song hành với DTO server, dùng trong `chat_repository` / `user_repository`.

Schema DB hiện hữu được tái khẳng định ở cuối file để tham chiếu nhanh.

---

## A. Backend DTOs

### `UserSummary`

Đại diện cho một user xuất hiện trong kết quả tìm kiếm.

| Field | Type | Nguồn | Note |
|-------|------|-------|------|
| `id` | `String` | `users.id` | định danh nội bộ (vd `u_<hex>`) |
| `username` | `String` | `users.username` | duy nhất, dùng làm phân biệt khi trùng `displayName` |
| `displayName` | `String` | `users.display_name` | hiển thị chính |

Validation: `id` không null, `username` không null, `displayName` không null. JPA `users` đã ràng buộc cả 3 NOT NULL.

### `ConversationSummary`

Đại diện một mục trong danh sách hội thoại.

| Field | Type | Nguồn | Note |
|-------|------|-------|------|
| `conversationId` | `String` | `conversations.id` | dùng cho debug / future reference |
| `peer` | `PeerInfo` | join `users` qua `conversation_members` | thành viên còn lại (không phải viewer) |
| `lastMessage` | `LastMessagePreview` | subquery `LATERAL` | bắt buộc — hội thoại không có tin nhắn KHÔNG vào kết quả (FR-011) |

### `PeerInfo`

| Field | Type | Nguồn |
|-------|------|-------|
| `id` | `String` | `users.id` |
| `username` | `String` | `users.username` |
| `displayName` | `String` | `users.display_name` |

### `LastMessagePreview`

| Field | Type | Nguồn | Note |
|-------|------|-------|------|
| `id` | `String` | `messages.id` | có thể dùng để định danh nếu cần |
| `text` | `String` | `substring(messages.text, 1, 200)` | server cắt tối đa 200 ký tự (FR-012) |
| `ts` | `long` | `messages.created_at.toEpochMilli()` | dùng cùng tên field như `MessagePayload` của feature 001 để client tái dùng |
| `senderIsMe` | `boolean` | `messages.sender_id == viewerId` | client hiển thị "Bạn: " khi `true` (FR-017) |

### `ConversationsListResponse`

| Field | Type | Note |
|-------|------|------|
| `items` | `List<ConversationSummary>` | sắp xếp theo `lastMessage.ts` giảm dần (FR-010) |

(Không có `hasMore` / `nextBefore` vì scope không có pagination — Assumption "<50 cuộc").

### `UserSearchResponse`

| Field | Type | Note |
|-------|------|------|
| `items` | `List<UserSummary>` | sắp xếp theo `username ASC`, tối đa 20 item (FR-004) |
| `query` | `String` | echo lại query đã trim (giúp client debug, optional) |

---

## B. Truy vấn

### Q1. Search user

**Input**:
- `viewerId: String` (từ JWT)
- `q: String` (từ query string, đã trim ở service)

**Service-level escape**: trước khi truyền xuống repo, biến đổi `q`:
1. Replace `\` → `\\`
2. Replace `%` → `\%`
3. Replace `_` → `\_`

Sau đó:
- `usernamePattern = q + "%"`
- `displayNamePattern = "%" + q + "%"`

**Repository (JPQL)**:

```hql
select new com.example.chat.user.UserSearchDtos$UserSummary(
        u.id, u.username, u.displayName)
from UserEntity u
where u.id <> :viewerId
  and (
       function('lower', u.username)     like function('lower', :usernamePattern) escape '\'
    or function('lower', u.displayName) like function('lower', :displayPattern)  escape '\'
  )
order by u.username asc
```

Pageable: `PageRequest.of(0, 20)` (limit hard).

**Output**: `List<UserSummary>`.

### Q2. List conversations

**Input**:
- `viewerId: String`

**Repository (native query — interface projection)**:

```sql
select
    c.id                                              as conversationId,
    peer.id                                           as peerId,
    peer.username                                     as peerUsername,
    peer.display_name                                 as peerDisplayName,
    last_msg.id                                       as lastMessageId,
    last_msg.sender_id                                as lastMessageSenderId,
    substring(last_msg.text from 1 for 200)            as lastMessageText,
    cast(extract(epoch from last_msg.created_at) * 1000 as bigint)
                                                       as lastMessageTs
from conversations c
join conversation_members me on me.conversation_id = c.id and me.user_id = :viewerId
join conversation_members peer_mem
        on peer_mem.conversation_id = c.id and peer_mem.user_id <> :viewerId
join users peer on peer.id = peer_mem.user_id
join lateral (
        select m.id, m.sender_id, m.text, m.created_at
        from messages m
        where m.conversation_id = c.id and m.deleted_at is null
        order by m.created_at desc
        limit 1
) last_msg on true
where c.type = 'dm'
order by last_msg.created_at desc
fetch first 200 rows only;
```

**Output**: `List<ConversationSummaryRow>` (interface), được service map sang `ConversationSummary` với `senderIsMe = (lastMessageSenderId == viewerId)`.

### Q3. Verify idempotency (đã có sẵn — chỉ test)

`MessageRepository.findBySenderIdAndClientMessageId(senderId, clientMessageId)` đã tồn tại. Test:
- POST `/api/chat/dm/{peer}/messages` với cùng `(senderId, clientMessageId)` 2 lần → 2 response có cùng `id`.
- DB chỉ có 1 row `messages` cho cặp đó.

---

## C. Frontend models (Dart)

### `UserSummary` — `chat_frontend/lib/data/models/user_summary.dart`

```dart
class UserSummary {
  final String id;
  final String username;
  final String displayName;

  const UserSummary({
    required this.id,
    required this.username,
    required this.displayName,
  });

  factory UserSummary.fromJson(Map<String, dynamic> json) => UserSummary(
        id: json['id'] as String,
        username: json['username'] as String,
        displayName: json['displayName'] as String,
      );
}
```

### `ConversationSummary` — `chat_frontend/lib/data/models/conversation_summary.dart`

```dart
class ConversationSummary {
  final String conversationId;
  final UserSummary peer;
  final LastMessagePreview lastMessage;

  const ConversationSummary({
    required this.conversationId,
    required this.peer,
    required this.lastMessage,
  });

  factory ConversationSummary.fromJson(Map<String, dynamic> json) =>
      ConversationSummary(
        conversationId: json['conversationId'] as String,
        peer: UserSummary.fromJson(json['peer'] as Map<String, dynamic>),
        lastMessage:
            LastMessagePreview.fromJson(json['lastMessage'] as Map<String, dynamic>),
      );
}

class LastMessagePreview {
  final String id;
  final String text;
  final int ts;
  final bool senderIsMe;

  const LastMessagePreview({
    required this.id,
    required this.text,
    required this.ts,
    required this.senderIsMe,
  });

  factory LastMessagePreview.fromJson(Map<String, dynamic> json) =>
      LastMessagePreview(
        id: json['id'] as String,
        text: json['text'] as String,
        ts: (json['ts'] as num).toInt(),
        senderIsMe: json['senderIsMe'] as bool,
      );
}
```

---

## D. Schema DB hiện hữu (tham chiếu)

Schema không thay đổi trong feature này. Liệt kê để dev đỡ phải mở file migration:

```
users
 ├── id              text PK
 ├── username        varchar(64) UNIQUE NOT NULL
 ├── password_hash   text NOT NULL
 ├── display_name    varchar(128) NOT NULL
 ├── avatar_url      varchar(512) NULL
 ├── created_at      timestamptz NOT NULL
 └── updated_at      timestamptz NULL

conversations
 ├── id              text PK
 ├── type            varchar(8) NOT NULL                 -- 'dm' | future: 'room'
 ├── dm_key          varchar(96) UNIQUE NULL             -- userA_userB (sorted)
 ├── name            varchar(128) NULL
 ├── created_by      varchar(40) NULL
 └── created_at      timestamptz NOT NULL

conversation_members
 ├── conversation_id text NOT NULL
 ├── user_id         text NOT NULL
 ├── role            varchar(16) NOT NULL                -- 'member' cho DM
 ├── joined_at       timestamptz NOT NULL
 └── PK (conversation_id, user_id)

messages
 ├── id               text PK
 ├── conversation_id  varchar(40) NOT NULL
 ├── sender_id        varchar(40) NOT NULL
 ├── client_message_id varchar(64) NULL                  -- idempotency key
 ├── content_type     varchar(16) NOT NULL               -- 'text' | future: 'image' | ...
 ├── text             text NULL
 ├── attachment_url   varchar(512) NULL
 ├── created_at       timestamptz NOT NULL
 ├── edited_at        timestamptz NULL
 └── deleted_at       timestamptz NULL                   -- soft delete (chưa có UX user-delete)
```

**Index có thể cần bổ sung** (chỉ thêm khi task verify thực sự cần):
- `messages(conversation_id, created_at DESC)` — hỗ trợ subquery LATERAL ở Q2.

**Không thêm trong feature này** (defer):
- `pg_trgm` GIN trên `users.display_name`.
- Unique constraint `(sender_id, client_message_id)` — application-level check là đủ ở quy mô hiện tại.

---

## E. State transitions

Feature này không định nghĩa transition mới. Tin nhắn vẫn theo lifecycle có sẵn: `created` → (optionally) `edited` → (optionally) `deleted`. Không có UX user-action sửa/xoá tin trong scope này.
