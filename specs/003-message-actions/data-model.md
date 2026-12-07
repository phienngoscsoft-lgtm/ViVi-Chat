# Data Model: Message Actions on DM

**Feature**: 003-message-actions | **Plan**: [plan.md](./plan.md) | **Spec**: [spec.md](./spec.md)

Phase 1 đầu ra — ER + DDL + entity mapping cho 5 migration mới (V5..V9).

---

## A. Tổng quan ER

```
              ┌────────────┐
              │   users    │
              └─────┬──────┘
                    │
       ┌────────────┼──────────────────────────┐
       │            │                          │
       ▼            ▼                          ▼
┌──────────────┐  ┌─────────────────┐    ┌──────────────────┐
│ message_     │  │ user_message_   │    │ message_forward_ │
│ bookmarks    │  │ hidden          │    │ batches          │
└──────┬───────┘  └────────┬────────┘    └────────┬─────────┘
       │                   │                      │ (caller_user_id, client_batch_id)
       │                   │                      │
       │                   │                      │
       ▼                   ▼                      │
    ┌────────────────────────────┐                │
    │         messages            │ ◄──────────── (forwarded_from_message_id, forward_batch_id)
    │  + recalled_at              │
    │  + reply_to_message_id      │
    │  + reply_to_snippet         │
    │  + reply_to_sender_name     │
    │  + reply_to_is_recalled     │
    │  + forwarded_from_message_id│
    │  + forward_batch_id         │
    └────────────────────────────┘
```

Trên `messages` đã có sẵn: `id`, `conversation_id`, `sender_id`, `client_message_id`, `content_type`, `text`, `attachment_url`, `created_at`, `edited_at`, `deleted_at`. **9 cột mới** thêm vào.

---

## B. DDL — Flyway migrations

### V5__message_recall_and_reply.sql

```sql
-- Recall metadata + reply ref (denormalized snapshot fields).
ALTER TABLE messages
    ADD COLUMN recalled_at              timestamptz,
    ADD COLUMN reply_to_message_id      varchar(40) REFERENCES messages(id) ON DELETE SET NULL,
    ADD COLUMN reply_to_snippet         varchar(80),
    ADD COLUMN reply_to_sender_name     varchar(128),
    ADD COLUMN reply_to_is_recalled     boolean NOT NULL DEFAULT false;

-- Index để hỗ trợ tìm các tin reply tới một tin cụ thể (khi tin gốc bị recall,
-- client tự cập nhật quote local nên backend không cần fanout. Index này để
-- audit / future "view all replies to X").
CREATE INDEX idx_messages_reply_to ON messages (reply_to_message_id)
    WHERE reply_to_message_id IS NOT NULL;

-- Partial index để query "tin chưa thu hồi của conversation X gần đây nhất"
-- chạy nhanh hơn (ConversationsService có thể tận dụng).
CREATE INDEX idx_messages_active ON messages (conversation_id, created_at DESC)
    WHERE deleted_at IS NULL AND recalled_at IS NULL;
```

### V6__message_forward.sql

```sql
-- Forward metadata. forwarded_from_message_id KHÔNG có FK constraint cứng vì
-- tin gốc có thể nằm trong DM mà recipient không phải member → không thể join
-- query thông thường. Chỉ là pointer audit.
ALTER TABLE messages
    ADD COLUMN forwarded_from_message_id varchar(40),
    ADD COLUMN forward_batch_id          varchar(40);

CREATE INDEX idx_messages_forwarded_from ON messages (forwarded_from_message_id)
    WHERE forwarded_from_message_id IS NOT NULL;

CREATE INDEX idx_messages_forward_batch ON messages (forward_batch_id)
    WHERE forward_batch_id IS NOT NULL;
```

### V7__message_bookmarks.sql

```sql
CREATE TABLE message_bookmarks (
    user_id        varchar(40)  NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    message_id     varchar(40)  NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
    bookmarked_at  timestamptz  NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, message_id)
);

-- List bookmark theo user, sort theo bookmarked_at desc.
CREATE INDEX idx_bookmarks_user_time ON message_bookmarks (user_id, bookmarked_at DESC);

-- Đếm bookmark theo user (cho limit check) — cùng index trên dùng được.
```

### V8__user_message_hidden.sql

```sql
CREATE TABLE user_message_hidden (
    user_id     varchar(40)  NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    message_id  varchar(40)  NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
    hidden_at   timestamptz  NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, message_id)
);

-- Anti-join filter trong MessageRepository.findHistory:
--   LEFT JOIN user_message_hidden h ON h.user_id=:viewer AND h.message_id=m.id
--   WHERE h.user_id IS NULL
-- index trên (user_id, message_id) đã cover qua PK.
```

### V9__message_forward_batches.sql

```sql
CREATE TABLE message_forward_batches (
    id                varchar(40)  PRIMARY KEY,           -- UUID server-side
    caller_user_id    varchar(40)  NOT NULL REFERENCES users(id),
    client_batch_id   varchar(64)  NOT NULL,
    created_at        timestamptz  NOT NULL DEFAULT now(),
    messages_count    integer      NOT NULL,
    recipients_count  integer      NOT NULL,
    response_json     text         NOT NULL                -- snapshot response để idempotent retry
);

-- Unique index cho idempotency lookup.
CREATE UNIQUE INDEX idx_forward_batches_caller_client ON message_forward_batches (caller_user_id, client_batch_id);
```

---

## C. Entity & Projection mapping (Java)

### C.1. Mở rộng `MessageEntity` (file `chat/message/MessageEntity.java`)

```java
@Column(name = "recalled_at")
private Instant recalledAt;

@Column(name = "reply_to_message_id", length = 40)
private String replyToMessageId;

@Column(name = "reply_to_snippet", length = 80)
private String replyToSnippet;

@Column(name = "reply_to_sender_name", length = 128)
private String replyToSenderName;

@Column(name = "reply_to_is_recalled", nullable = false)
private boolean replyToIsRecalled;

@Column(name = "forwarded_from_message_id", length = 40)
private String forwardedFromMessageId;

@Column(name = "forward_batch_id", length = 40)
private String forwardBatchId;

// getters/setters bổ sung tương ứng (giữ style hiện có của file)
```

### C.2. Mới `MessageBookmarkEntity` (file `chat/bookmark/MessageBookmarkEntity.java`)

```java
@Entity
@Table(name = "message_bookmarks")
@IdClass(MessageBookmarkId.class)
public class MessageBookmarkEntity {
    @Id @Column(name = "user_id", length = 40)
    private String userId;

    @Id @Column(name = "message_id", length = 40)
    private String messageId;

    @Column(name = "bookmarked_at", nullable = false)
    private Instant bookmarkedAt;

    // getters/setters
}

public record MessageBookmarkId(String userId, String messageId) implements Serializable {}
```

### C.3. Mới `UserMessageHiddenEntity` (file `chat/userstate/UserMessageHiddenEntity.java`)

Cấu trúc đối xứng với bookmark — `IdClass`, 3 cột.

### C.4. Mới `MessageForwardBatchEntity` (file `chat/forward/MessageForwardBatchEntity.java`)

```java
@Entity
@Table(name = "message_forward_batches")
public class MessageForwardBatchEntity {
    @Id @Column(length = 40)
    private String id;

    @Column(name = "caller_user_id", nullable = false, length = 40)
    private String callerUserId;

    @Column(name = "client_batch_id", nullable = false, length = 64)
    private String clientBatchId;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "messages_count", nullable = false)
    private int messagesCount;

    @Column(name = "recipients_count", nullable = false)
    private int recipientsCount;

    @Column(name = "response_json", nullable = false, columnDefinition = "text")
    private String responseJson;
}
```

### C.5. Projection cho history (file `chat/message/MessageHistoryRow.java`)

Interface projection để JPQL/native trả về DTO mỏng (không gồm text khi `recalledAt != null`):

```java
public interface MessageHistoryRow {
    String getId();
    String getConversationId();
    String getSenderId();
    String getText();              // sẽ null khi recalled
    Instant getCreatedAt();
    Instant getRecalledAt();
    String getReplyToMessageId();
    String getReplyToSnippet();
    String getReplyToSenderName();
    Boolean getReplyToIsRecalled();
    String getForwardedFromMessageId();
    // ...
    default boolean isRecalled() { return getRecalledAt() != null; }
    default boolean isForwarded() { return getForwardedFromMessageId() != null; }
}
```

JPQL `SELECT m FROM MessageEntity m WHERE ...` trả về entity; map sang projection ở service. Hoặc dùng `@Query(value=..., nativeQuery=true)` map trực tiếp.

### C.6. Mở rộng `DmDtos.MessagePayload` (file `chat/dm/DmDtos.java`)

```java
public record MessagePayload(
    String id,
    String from,
    String text,                // null nếu isRecalled
    long ts,
    String clientMessageId,
    List<ReactionItem> reactions,
    boolean isRecalled,
    boolean isForwarded,
    ReplyToRef replyTo          // null nếu không reply
) {}

public record ReplyToRef(
    String messageId,
    String snippet,
    String senderName,
    boolean isRecalled
) {}
```

---

## D. Validation rules (từ FR)

| Field | Rule | FR ref |
|---|---|---|
| `reply_to_snippet` | NULL hoặc length 1..80 (auto-cắt tại service khi gửi) | FR-002 |
| `reply_to_sender_name` | NULL hoặc length 1..128 | FR-002 |
| `bookmark_count_per_user` | ≤ 1000 (check ở service trước INSERT) | FR-032 |
| `forward batch.messages_count` | 1..20 | FR-027 |
| `forward batch.recipients_count` | 1..10 | FR-027 |
| `recall.caller` | == `messages.sender_id` | FR-009 |
| `hide.message_id` | tin phải thuộc DM mà user là thành viên | FR-016 |
| `text on recalled message` | NULL (server-side cleared) | FR-010 |

---

## E. State transitions

### E.1. `messages.recalled_at`

```
NULL ──(recall by sender)──> NOT NULL (never goes back to NULL)
```

Sau khi NOT NULL: text = NULL, attachment_url = NULL, reactions xoá hết, pin tự bỏ.

### E.2. `messages.reply_to_is_recalled`

Snapshot tại thời điểm tạo. KHÔNG cập nhật khi tin gốc recall sau đó. Runtime client tự re-evaluate qua field `replyTo.isRecalled` mà server tính bằng JOIN với `messages.recalled_at` của tin gốc khi serve API.

### E.3. `message_bookmarks` cho 1 (user, message)

```
∅ ──(POST bookmark)──> exists ──(DELETE bookmark)──> ∅
   └ cascade khi user.deleted hoặc message.deleted (hard)
   └ tự xoá khi user hide cùng message (FR-034) — service Hide gọi `bookmarkRepo.deleteByUserAndMessage`
```

### E.4. `user_message_hidden` cho 1 (user, message)

```
∅ ──(POST hide)──> exists (irreversible trong scope này — FR-021)
```

### E.5. `message_forward_batches` (1 batch)

```
N/A ──(POST forward với clientBatchId)──> exists (immutable)
   └ retry cùng clientBatchId trả response_json đã lưu (idempotent)
```

---

## F. Cascade & retention rules

| Trigger | Action | Source FR |
|---|---|---|
| `messages.recalled_at` chuyển NULL → NOT NULL | DELETE FROM `message_reactions` WHERE message_id=?; DELETE FROM `message_pins` WHERE message_id=? + INSERT `message_pin_events` (action=unpin, reason=recall); UPDATE `messages` SET text=NULL, attachment_url=NULL | FR-013, FR-013a, FR-010 |
| `messages.recalled_at` chuyển NULL → NOT NULL | `message_bookmarks` GIỮ nguyên (không cascade) | FR-013b |
| `user_message_hidden` row INSERT | DELETE FROM `message_bookmarks` WHERE (user_id, message_id) match | FR-034 |
| `users` row DELETE | CASCADE `message_bookmarks`, `user_message_hidden`, `message_forward_batches` | FK ON DELETE CASCADE |
| `messages` row DELETE hard | CASCADE `message_bookmarks`, `user_message_hidden`; SET NULL `messages.reply_to_message_id` ở các tin con | FK rules |

---

## G. Frontend models (Dart)

### G.1. Mở rộng `data/models/message.dart`

```dart
class ChatMessage {
  // đã có: id, from, text, ts, clientMessageId, reactions
  final bool isRecalled;
  final bool isForwarded;
  final ReplyToRef? replyTo;
  // ...
}

class ReplyToRef {
  final String messageId;
  final String snippet;
  final String senderName;
  final bool isRecalled;
  // fromJson/toJson
}
```

### G.2. Mới `data/models/bookmark_entry.dart`

```dart
class BookmarkEntry {
  final ChatMessage message;
  final ConversationPeerInfo originDm;  // peer của DM gốc + conversationId
  final int bookmarkedAt;
}
```

### G.3. Mới `data/models/forward_request.dart`

```dart
class ForwardRequest {
  final List<String> messageIds;
  final List<String> recipientUserIds;
  final String clientBatchId;
}

class ForwardResponse {
  final List<ForwardedMessageEntry> created;  // mỗi entry chỉ id + recipientUserId + conversationId
  final String batchId;
}
```
