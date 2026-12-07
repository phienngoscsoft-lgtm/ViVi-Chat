# Data Model — Feature 013 Conversation Info Panel

**Date**: 2026-05-19

Tài liệu mô tả delta schema, entity mở rộng, DTO, và các query mẫu.

---

## 1. Migration Flyway

### `V14__conversation_member_pin_mute.sql`

```sql
ALTER TABLE conversation_members
  ADD COLUMN pinned_at   TIMESTAMPTZ NULL,
  ADD COLUMN muted_until TIMESTAMPTZ NULL;

-- Index cho sort danh sách conversation theo pinned trên cùng
CREATE INDEX idx_conv_members_user_pinned
  ON conversation_members (user_id, pinned_at DESC NULLS LAST);

COMMENT ON COLUMN conversation_members.pinned_at IS
  'NULL = không pin. Timestamp = thời điểm user ghim conversation. Sort DESC NULLS LAST để pinned lên đầu.';
COMMENT ON COLUMN conversation_members.muted_until IS
  'NULL = không mute. Timestamp tương lai = thời điểm mute hết hiệu lực. Năm 9999-12-31 = mute vĩnh viễn.';
```

### `V15__messages_has_url.sql`

```sql
ALTER TABLE messages
  ADD COLUMN has_url   BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN first_url TEXT    NULL;

-- Partial index cho aggregator: chỉ index tin có URL
CREATE INDEX idx_messages_conv_has_url_created
  ON messages (conversation_id, created_at DESC)
  WHERE has_url = TRUE;

COMMENT ON COLUMN messages.has_url IS
  'TRUE nếu text chứa ít nhất 1 URL https?://. Set bởi DmService khi gửi tin.';
COMMENT ON COLUMN messages.first_url IS
  'URL đầu tiên trích từ text (regex https?://[^\s)]+). NULL nếu has_url=FALSE.';
```

---

## 2. Entity changes

### `ConversationMemberEntity` (mở rộng)

```java
@Entity
@Table(name = "conversation_members")
public class ConversationMemberEntity {
    // … các field hiện có (id, conversationId, userId, lastReadMessageId, joinedAt) …

    @Column(name = "pinned_at")
    private Instant pinnedAt;          // null = không pin

    @Column(name = "muted_until")
    private Instant mutedUntil;        // null = không mute

    public boolean isPinned()    { return pinnedAt != null; }
    public boolean isMutedNow()  { return mutedUntil != null && mutedUntil.isAfter(Instant.now()); }
}
```

### `MessageEntity` (mở rộng)

```java
@Entity
@Table(name = "messages")
public class MessageEntity {
    // … các field hiện có …

    @Column(name = "has_url", nullable = false)
    private boolean hasUrl;             // default false từ DB

    @Column(name = "first_url")
    private String firstUrl;            // null nếu hasUrl=false
}
```

### `UrlExtractor` (utility mới)

```java
package com.example.chat.chat.message;

public final class UrlExtractor {
    private static final Pattern URL_PATTERN =
        Pattern.compile("https?://[^\\s)]+", Pattern.CASE_INSENSITIVE);

    private UrlExtractor() {}

    /** Trả URL đầu tiên trong text, hoặc null nếu không có. */
    public static String firstUrlIn(String text) {
        if (text == null || text.isBlank()) return null;
        Matcher m = URL_PATTERN.matcher(text);
        return m.find() ? m.group() : null;
    }

    public static boolean containsUrl(String text) {
        return firstUrlIn(text) != null;
    }
}
```

---

## 3. DTO (record)

### Header / info

```java
// chat/conversation/info/ConversationInfoDtos.java
public final class ConversationInfoDtos {
    public record PeerDto(
        long   id,
        String username,
        String displayName,
        String avatarUrl,
        Instant lastSeenAt,   // nullable — best-effort presence
        boolean online
    ) {}

    public record ConversationInfoDto(
        long    conversationId,
        String  type,             // "dm" | "room" (chỉ "dm" ở 013)
        PeerDto peer,             // null nếu room
        boolean isPinned,
        Instant pinnedAt,
        Instant mutedUntil,       // null nếu không mute
        long    mediaCount,
        long    fileCount,
        long    linkCount
    ) {}
}
```

### Media / File / Link items

```java
// chat/conversation/media/ConversationMediaDtos.java
public final class ConversationMediaDtos {

    public record MediaItemDto(
        long    messageId,
        long    senderId,
        String  contentType,      // "image" | "video"
        String  url,              // attachment_url
        String  mime,             // attachment_mime
        Long    width,            // attachment_width nullable
        Long    height,
        Long    durationMs,       // chỉ video
        Instant createdAt
    ) {}

    public record FileItemDto(
        long    messageId,
        long    senderId,
        String  name,             // attachment_name
        String  url,              // attachment_url
        String  mime,
        Long    sizeBytes,
        Instant createdAt
    ) {}

    public record LinkItemDto(
        long    messageId,
        long    senderId,
        String  url,              // first_url
        String  domain,           // extract từ first_url
        String  snippet,          // text preview ngắn (max 80 chars, optional)
        Instant createdAt
    ) {}

    public record PageDto<T>(
        List<T> items,
        Instant nextBefore        // null nếu hết
    ) {}
}
```

### Preferences

```java
// chat/conversation/preferences/ConversationPreferencesDtos.java
public final class ConversationPreferencesDtos {
    public record PinRequest(boolean pinned) {}
    public record MuteRequest(Integer durationMinutes) {} // null=unmute; -1=forever; >0=phút
    public record PinResponse(boolean pinned, Instant pinnedAt) {}
    public record MuteResponse(Instant mutedUntil) {}
}
```

### `ConversationSummary` (đã có — cần mở rộng)

```java
public record ConversationSummary(
    long      conversationId,
    String    type,
    PeerDto   peer,
    Instant   lastMessageAt,
    String    lastMessagePreview,
    long      unreadCount,
    // MỚI:
    boolean   isPinned,
    Instant   mutedUntil
) {}
```

---

## 4. Query mẫu (Repository / JPQL / native)

### 4.1 Media (image + video) gần nhất

```sql
SELECT m.id, m.sender_id, m.content_type, m.attachment_url, m.attachment_mime,
       m.attachment_width, m.attachment_height, m.attachment_duration_ms, m.created_at
FROM messages m
WHERE m.conversation_id = :conversationId
  AND m.content_type IN ('image','video')
  AND m.recalled_at IS NULL
  AND m.deleted_at IS NULL
  AND (:before IS NULL OR m.created_at < :before)
ORDER BY m.created_at DESC
LIMIT :limit;
```

Tham số: `:conversationId`, `:before` (ISO timestamp hoặc NULL), `:limit` (max 50).

### 4.2 File gần nhất

```sql
SELECT m.id, m.sender_id, m.attachment_name, m.attachment_url, m.attachment_mime,
       m.attachment_size, m.created_at
FROM messages m
WHERE m.conversation_id = :conversationId
  AND m.content_type = 'file'
  AND m.recalled_at IS NULL
  AND m.deleted_at IS NULL
  AND (:before IS NULL OR m.created_at < :before)
ORDER BY m.created_at DESC
LIMIT :limit;
```

### 4.3 Link gần nhất

```sql
SELECT m.id, m.sender_id, m.first_url, m.text, m.created_at
FROM messages m
WHERE m.conversation_id = :conversationId
  AND m.has_url = TRUE
  AND m.recalled_at IS NULL
  AND m.deleted_at IS NULL
  AND (:before IS NULL OR m.created_at < :before)
ORDER BY m.created_at DESC
LIMIT :limit;
```

Index `idx_messages_conv_has_url_created` cover được query này.

### 4.4 Conversation info (counters)

```sql
SELECT
  (SELECT COUNT(*) FROM messages m
     WHERE m.conversation_id = :cid AND m.content_type IN ('image','video')
       AND m.recalled_at IS NULL AND m.deleted_at IS NULL) AS media_count,
  (SELECT COUNT(*) FROM messages m
     WHERE m.conversation_id = :cid AND m.content_type = 'file'
       AND m.recalled_at IS NULL AND m.deleted_at IS NULL) AS file_count,
  (SELECT COUNT(*) FROM messages m
     WHERE m.conversation_id = :cid AND m.has_url = TRUE
       AND m.recalled_at IS NULL AND m.deleted_at IS NULL) AS link_count;
```

Có thể inline trong service hoặc gọi 3 query riêng — đơn giản và rõ.

### 4.5 List conversations với pin/mute (sửa endpoint hiện có)

```sql
SELECT c.id, c.type, /* peer, last_message ... */,
       cm.pinned_at, cm.muted_until
FROM conversations c
  JOIN conversation_members cm ON cm.conversation_id = c.id
WHERE cm.user_id = :me
ORDER BY cm.pinned_at DESC NULLS LAST, c.last_message_at DESC;
```

`isPinned = (pinned_at IS NOT NULL)`. `mutedUntil` trả nguyên giá trị; client check `> now()` để render.

---

## 5. State transitions

### Pin

```
NULL (unpinned) --[PUT /pin {pinned:true}]--> NOW() (pinned)
NOW() (pinned)  --[PUT /pin {pinned:false}]--> NULL (unpinned)
```

### Mute

```
NULL (unmuted)
  --[PUT /mute {durationMinutes:60}]-->   now()+60min
  --[PUT /mute {durationMinutes:-1}]-->   9999-12-31T23:59:59Z
  --[PUT /mute {durationMinutes:null}]--> NULL  (unmute thủ công)

t > muted_until → coi như NULL (client tự xử lý, không cần API).
```

---

## 6. Validation rules

| Field | Rule |
|---|---|
| `PinRequest.pinned` | non-null bool |
| `MuteRequest.durationMinutes` | null \| -1 \| (1..43200) — tối đa 30 ngày trừ vĩnh viễn |
| Endpoint path `{conversationId}` | long > 0, conversation phải tồn tại + user phải là member |
| Query `before` | ISO-8601 timestamp; nếu invalid → 400 BAD_REQUEST |
| Query `limit` | int 1..50 (default tùy endpoint: media=8, file/link=5) |
| URL regex | `https?://[^\s)]+`, case-insensitive |

---

## 7. Bảo mật

- Tất cả endpoint kiểm tra `userId` (từ JWT) ∈ `conversation_members.user_id WHERE conversation_id = :path`. Nếu không → **403 FORBIDDEN** với `ApiError{error:"FORBIDDEN", message:"Not a member of this conversation"}`.
- Không bao giờ log `first_url` hoặc payload mute/pin (có thể chứa thông tin riêng tư đối tượng chat).
