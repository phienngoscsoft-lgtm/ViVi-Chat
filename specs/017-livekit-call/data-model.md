# Data Model: 017-livekit-call

**Migration**: `chat-backend/src/main/resources/db/migration/V43__call.sql`

## Bảng `calls`

Một phiên gọi thuộc về đúng một conversation (DM hoặc room).

| Cột | Kiểu | Ràng buộc | Ghi chú |
|---|---|---|---|
| `id` | VARCHAR(31) PK | `call_` + ULID | dùng làm tên room LiveKit `call-<id>` |
| `conversation_id` | VARCHAR(31) NOT NULL | FK → `conversations.id`, INDEX | |
| `initiator_id` | VARCHAR(31) NOT NULL | FK → `users.id` | người bắt đầu gọi |
| `media_type` | VARCHAR(8) NOT NULL | `audio` \| `video` | loại lúc khởi tạo (bật video sau không đổi giá trị này) |
| `status` | VARCHAR(8) NOT NULL | `ringing` \| `active` \| `ended` | |
| `outcome` | VARCHAR(16) NULL | `completed` \| `missed` \| `declined` \| `cancelled` \| `busy` \| `disconnected` | NOT NULL khi `status=ended` |
| `ring_started_at` | TIMESTAMPTZ NOT NULL | | mốc tính timeout 60s |
| `answered_at` | TIMESTAMPTZ NULL | | mốc tính duration |
| `ended_at` | TIMESTAMPTZ NULL | | |
| `message_id` | VARCHAR(31) NULL | FK → `messages.id` | tin nhắn hệ thống đã chèn (idempotency FR-007) |

**Partial unique index** — enforce "một conversation chỉ có một cuộc gọi đang sống"
(edge case gọi trùng / join cuộc có sẵn):

```sql
CREATE UNIQUE INDEX uq_calls_live_per_conversation
  ON calls (conversation_id) WHERE status IN ('ringing', 'active');
```

## Bảng `call_participants`

Một người trong một cuộc gọi. Ghi lần vào/rời mới nhất (không lưu từng lượt vào-ra —
đủ cho giai đoạn 1).

| Cột | Kiểu | Ràng buộc | Ghi chú |
|---|---|---|---|
| `call_id` | VARCHAR(31) | PK(call_id, user_id), FK → `calls.id` | |
| `user_id` | VARCHAR(31) | PK(call_id, user_id), FK → `users.id` | |
| `state` | VARCHAR(12) NOT NULL | `invited` \| `joined` \| `left` \| `declined` \| `missed` | |
| `joined_at` | TIMESTAMPTZ NULL | | set khi webhook `participant_joined` |
| `left_at` | TIMESTAMPTZ NULL | | set khi webhook `participant_left` |
| `disconnected_at` | TIMESTAMPTZ NULL | | mốc tính grace 30s (FR-012); NULL khi đang kết nối ổn |

**Busy check (FR-008)**: user bận ⇔ tồn tại row `call_participants` có
`state='joined'` trong call `status IN ('ringing','active')` — hoặc là initiator của
call `ringing`. Truy vấn qua index:

```sql
CREATE INDEX idx_call_participants_user_live ON call_participants (user_id, state);
```

## State machine `calls.status` / `outcome`

```
                    ┌──────────── accept đầu tiên (webhook joined) ────────────┐
                    │                                                          ▼
  POST /api/calls → RINGING ──┬─ tất cả decline (1-1: 1 người) → ENDED(declined)
                              ├─ initiator cancel               → ENDED(cancelled)
                              ├─ timeout 60s không ai nhận      → ENDED(missed)
                              └─ callee bận (chặn ngay lúc tạo) → ENDED(busy)*
                    ACTIVE ───┬─ người cuối rời / room_finished → ENDED(completed)
                              └─ mất kết nối cả 2 phía > 30s    → ENDED(disconnected)
```

\* `busy` chỉ áp dụng cho gọi 1-1 khi callee đang bận; gọi nhóm thì người bận đơn giản
không đổ chuông (đánh dấu participant `missed`).

Chuyển trạng thái chỉ do `CallLifecycleService` thực hiện (một chỗ duy nhất), mỗi lần
chuyển sang `ENDED` chèn đúng một tin nhắn hệ thống (guard bằng `message_id IS NULL`
+ UPDATE có điều kiện — idempotent với webhook trùng/retry).

## Tin nhắn cuộc gọi (không đổi schema `messages`)

- `messages.content_type = 'call'` (hằng mới trong `MessageContentType`).
- `messages.metadata` (JSONB) thêm các khóa phẳng snake_case — theo đúng khuôn
  metadata hiện có (`location_lat`, `poll_id`…), không lồng object:

```json
{
  "call_id": "call_01J...",
  "call_media_type": "video",
  "call_outcome": "completed",
  "call_duration_seconds": 272,
  "call_initiator_id": "u_01H..."
}
```

- `DmDtos.MessagePayload` thêm field `callRef` (record `CallRef` trong `CallDtos`) —
  đúng tiền lệ field `poll`.
- `text` của message đặt nhãn fallback tiếng Việt ("Cuộc gọi thoại", "Cuộc gọi nhỡ"…)
  để client cũ / preview "tin cuối" hiển thị được ngay.

## Quan hệ với entity hiện có

- `conversations` / `conversation_members`: nguồn sự thật membership — mọi kiểm tra
  quyền tạo/join call đi qua `RoomAccessGuard` (room) hoặc suffix check dm_key (DM).
- `messages`: nhận tin nhắn hệ thống cuộc gọi qua pipeline `jdbcSave` + outbox hiện có.
- Không FK từ LiveKit room về DB — tên room `call-<id>` là liên kết mềm; LiveKit
  không giữ trạng thái lâu dài (room tự hủy khi trống).
