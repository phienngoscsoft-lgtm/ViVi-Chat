# Data Model — Feature 014 Group Chat

**Date**: 2026-05-20 | **Phase 1**

---

## 1. Migration V17 — Mở rộng `conversations` cho ROOM metadata

```sql
-- chat-backend/src/main/resources/db/migration/V17__room_metadata.sql

ALTER TABLE conversations
    ADD COLUMN name             TEXT NULL,
    ADD COLUMN avatar_url       TEXT NULL,
    ADD COLUMN created_by       BIGINT NULL REFERENCES users(id) ON DELETE SET NULL,
    ADD COLUMN client_room_id   TEXT NULL,
    ADD COLUMN deleted_at       TIMESTAMPTZ NULL;

-- Partial unique index cho idempotent createRoom
CREATE UNIQUE INDEX idx_conversations_client_room_id
    ON conversations(client_room_id)
    WHERE client_room_id IS NOT NULL;

-- Tối ưu truy vấn list-conversations đã loại bỏ ROOM soft-deleted
CREATE INDEX idx_conversations_active
    ON conversations(id)
    WHERE deleted_at IS NULL;

COMMENT ON COLUMN conversations.name           IS 'Tên nhóm (ROOM only); DM giữ NULL';
COMMENT ON COLUMN conversations.avatar_url     IS 'URL avatar nhóm (phase 2 mới upload thực)';
COMMENT ON COLUMN conversations.created_by     IS 'Người tạo nhóm; NULL cho DM';
COMMENT ON COLUMN conversations.client_room_id IS 'Idempotency key do client cung cấp khi createRoom';
COMMENT ON COLUMN conversations.deleted_at     IS 'Soft-delete timestamp; NULL = đang hoạt động';
```

**Notes**:
- `ON DELETE SET NULL` cho `created_by`: nếu admin support xoá user thì nhóm vẫn tồn tại với `created_by=NULL` (lịch sử ai tạo không còn nhưng nhóm chạy được).
- DM tiếp tục có `name=NULL`, `avatar_url=NULL`, `created_by=NULL`, `client_room_id=NULL`, `deleted_at=NULL` — không backfill.
- Constraint "ROOM phải có `name` IS NOT NULL" KHÔNG đặt ở DB (vì name có thể tự sinh ở app khi rỗng); validate app-level.

---

## 2. Migration V18 — Role + joined_at cho member

```sql
-- chat-backend/src/main/resources/db/migration/V18__member_role.sql

ALTER TABLE conversation_members
    ADD COLUMN role        VARCHAR(16) NOT NULL DEFAULT 'MEMBER',
    ADD COLUMN joined_at   TIMESTAMPTZ NOT NULL DEFAULT now();

-- Check constraint: chỉ accept 2 giá trị ADMIN/MEMBER
ALTER TABLE conversation_members
    ADD CONSTRAINT ck_conv_members_role
    CHECK (role IN ('ADMIN', 'MEMBER'));

-- Index hỗ trợ "thành viên cũ nhất chưa-phải-admin" cho auto-promote
CREATE INDEX idx_conv_members_room_joined
    ON conversation_members(conversation_id, joined_at ASC)
    WHERE role = 'MEMBER';

COMMENT ON COLUMN conversation_members.role      IS 'ADMIN hoặc MEMBER (ROOM only — DM giữ MEMBER mặc định)';
COMMENT ON COLUMN conversation_members.joined_at IS 'Thời điểm thêm vào conversation';
```

**Notes**:
- Backfill: tất cả DM members hiện tại được set `role='MEMBER'`, `joined_at=now()`. DM không sử dụng role nên không sao.
- Khi tạo nhóm mới: creator được INSERT với `role='ADMIN'`, các thành viên khác `role='MEMBER'`.

---

## 3. Entity — Java JPA

### 3.1 `ConversationEntity` (sửa — thêm 5 field)

```java
@Entity @Table(name = "conversations")
public class ConversationEntity {
    @Id @GeneratedValue(strategy = IDENTITY)
    private Long id;

    @Enumerated(STRING)
    private ConversationType type;  // DM, ROOM (đã có)

    // ... last_message_id, last_message_at, created_at (đã có) ...

    // MỚI (V17)
    @Column private String  name;
    @Column(name = "avatar_url")     private String  avatarUrl;
    @Column(name = "created_by")     private Long    createdBy;
    @Column(name = "client_room_id") private String  clientRoomId;
    @Column(name = "deleted_at")     private Instant deletedAt;

    public boolean isRoom()        { return type == ConversationType.ROOM; }
    public boolean isActive()      { return deletedAt == null; }
    public boolean isSoftDeleted() { return deletedAt != null; }
}
```

### 3.2 `ConversationMemberEntity` (sửa — thêm 2 field)

```java
@Entity @Table(name = "conversation_members")
public class ConversationMemberEntity {
    @EmbeddedId
    private ConversationMemberId id;  // (conversationId, userId) — đã có

    // ... pinned_at, muted_until (đã có ở feature 013) ...

    // MỚI (V18)
    @Column(nullable = false, length = 16)
    @Enumerated(STRING)
    private MemberRole role = MemberRole.MEMBER;

    @Column(name = "joined_at", nullable = false)
    private Instant joinedAt = Instant.now();

    public boolean isAdmin() { return role == MemberRole.ADMIN; }
}

public enum MemberRole { ADMIN, MEMBER }
```

---

## 4. DTOs (record)

### 4.1 RoomDtos.java (package `chat/room/`)

```java
public record CreateRoomRequest(
    String name,                 // optional, ≤100 ký tự
    List<Long> memberIds,        // ≥2 (không tính creator), tổng ≤99 (creator thêm sau)
    String clientRoomId          // optional UUID
) {}

public record RoomDto(
    long      id,
    String    name,
    String    avatarUrl,
    int       memberCount,
    Long      createdBy,
    Instant   createdAt,
    String    myRole             // "ADMIN" | "MEMBER"
) {}

public record UpdateRoomRequest(
    String name,                 // optional, nếu set thì không rỗng và ≤100 ký tự
    String avatarUrl             // optional
) {}

public record AddMembersRequest(
    List<Long> memberIds         // ≥1, không trùng với member hiện có, không vượt giới hạn 100
) {}

public record RoomMemberDto(
    long    userId,
    String  username,
    String  displayName,
    String  avatarUrl,
    String  role,                // "ADMIN" | "MEMBER"
    Instant joinedAt
) {}

public record ChangeRoleRequest(
    String role                  // "ADMIN" | "MEMBER"
) {}
```

### 4.2 ConversationSummary (cập nhật — feature 013 đã có)

```java
public record ConversationSummary(
    long    conversationId,
    String  type,                // "DM" | "ROOM"
    // === DM specific ===
    PeerInfo peer,               // NULL cho ROOM
    // === ROOM specific ===
    String  name,                // NULL cho DM
    String  avatarUrl,           // NULL cho DM
    Integer memberCount,         // NULL cho DM
    // === common ===
    String  lastMessagePreview,
    String  lastMessageSenderDisplayName,  // NULL nếu DM hoặc lastMessage là của caller
    Instant lastMessageAt,
    boolean isPinned,
    Instant mutedUntil,
    int     unreadCount
) {}
```

---

## 5. Query patterns

### 5.1 Tạo nhóm (transaction)

```sql
-- (1) Idempotency check
SELECT id FROM conversations
WHERE client_room_id = :clientRoomId
  AND created_by = :creatorId;
-- nếu trả id → return room hiện có (200 OK), KHÔNG tạo mới

-- (2) Insert conversation
INSERT INTO conversations (type, name, created_by, client_room_id, last_message_at)
VALUES ('ROOM', :name, :creatorId, :clientRoomId, now())
RETURNING id;

-- (3) Insert creator as ADMIN
INSERT INTO conversation_members (conversation_id, user_id, role, joined_at)
VALUES (:roomId, :creatorId, 'ADMIN', now());

-- (4) Insert other members as MEMBER (batch)
INSERT INTO conversation_members (conversation_id, user_id, role, joined_at)
VALUES (:roomId, :memberId1, 'MEMBER', now()),
       (:roomId, :memberId2, 'MEMBER', now());
-- ON CONFLICT DO NOTHING (idempotent với member trùng)
```

### 5.2 Verify membership (mọi endpoint room)

```sql
SELECT 1 FROM conversation_members cm
JOIN conversations c ON c.id = cm.conversation_id
WHERE cm.conversation_id = :roomId
  AND cm.user_id = :callerId
  AND c.deleted_at IS NULL
  AND c.type = 'ROOM';
```

→ Empty result → 403 FORBIDDEN.

### 5.3 Auto-promote admin cuối khi rời nhóm

```sql
-- transaction begin
-- (1) lấy role caller
SELECT role FROM conversation_members
WHERE conversation_id = :roomId AND user_id = :callerId;

-- (2) đếm số admin còn lại nếu caller rời
SELECT COUNT(*) FROM conversation_members
WHERE conversation_id = :roomId
  AND role = 'ADMIN'
  AND user_id != :callerId;
-- nếu = 0 VÀ caller là ADMIN → cần promote

-- (3) promote thành viên cũ nhất
UPDATE conversation_members
SET role = 'ADMIN'
WHERE conversation_id = :roomId
  AND role = 'MEMBER'
ORDER BY joined_at ASC
LIMIT 1
-- (Postgres: dùng CTE/subquery vì UPDATE không có ORDER BY trực tiếp)
;

-- (4) delete caller
DELETE FROM conversation_members
WHERE conversation_id = :roomId AND user_id = :callerId;

-- (5) đếm tổng members còn lại
SELECT COUNT(*) FROM conversation_members WHERE conversation_id = :roomId;
-- nếu = 0 → soft-delete nhóm
UPDATE conversations SET deleted_at = now() WHERE id = :roomId;

-- commit
```

### 5.4 List conversations (DM + ROOM)

```sql
SELECT
    c.id AS conversation_id,
    c.type,
    c.name,
    c.avatar_url,
    (SELECT COUNT(*) FROM conversation_members cm2
        WHERE cm2.conversation_id = c.id) AS member_count,
    -- peer info chỉ cho DM ...
    cm.pinned_at,
    cm.muted_until,
    c.last_message_id,
    -- last_message preview + sender_display_name JOIN messages + users
    m.text AS last_message_preview,
    u_sender.display_name AS last_message_sender_display_name
FROM conversation_members cm
JOIN conversations c ON c.id = cm.conversation_id
LEFT JOIN messages m ON m.id = c.last_message_id
LEFT JOIN users u_sender ON u_sender.id = m.sender_id
WHERE cm.user_id = :callerId
  AND c.deleted_at IS NULL
ORDER BY
    cm.pinned_at DESC NULLS LAST,
    c.last_message_at DESC NULLS LAST;
```

---

## 6. Centrifugo channels & events

| Channel | Publisher | Subscriber | Event types |
|---------|-----------|------------|-------------|
| `chat:room:{roomId}` | Backend (after persist) | Tất cả member của room | `message.new`, `message.recalled`, `room.updated`, `room.deleted`, `room.member_added`, `room.member_removed`, `room.member_role_changed` |
| `system:{userId}` | Backend | User cụ thể (personal) | `room.joined` (khi được thêm vào nhóm mới), `room.kicked` (khi bị kick) |

Subscribe token cấp qua `GET /api/centrifugo/token?channel=chat:room:<id>` — backend verify membership trước khi cấp.

---

## 7. Quan hệ ER (text-format)

```
users  ────────┬─────────────────────────────────────┐
               │ 1:N                                 │ 1:N
               ▼                                     ▼
       conversation_members                  conversations (type=DM|ROOM)
       (composite PK: conversation_id, user_id)         │
               │                                         │ 1:N
               │ joined_at, role,                        ▼
               │ pinned_at, muted_until           messages
               │                                  (existing,
               └──── N:1 conversation_id ──────►   contentType, text, attachment, sticker_id, link_*)
```

---

## 8. Backfill & rollback

**Backfill**:
- V17/V18 đều thêm cột nullable hoặc có DEFAULT → KHÔNG cần backfill data.
- DM cũ tự nhiên có `name=NULL`, `created_by=NULL`, `deleted_at=NULL`, `role='MEMBER'`, `joined_at=now()` (now là thời điểm migrate). Không ảnh hưởng DM logic.

**Rollback** (nếu cần rollback V17/V18):
- `ALTER TABLE conversations DROP COLUMN name, ..., deleted_at;`
- `ALTER TABLE conversation_members DROP COLUMN role, joined_at;`
- KHÔNG xoá data trong bảng `messages` — vì messages của room vẫn còn sẽ leak. Rollback chỉ an toàn khi chưa có room nào được tạo.
