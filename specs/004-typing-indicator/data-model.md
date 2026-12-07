# Data Model: Typing Indicator (004)

**Feature**: [spec.md](./spec.md) — **Plan**: [plan.md](./plan.md) — **Phase 1 output**.

Typing là một feature **ephemeral**: không có entity persist vào Postgres, không có Flyway migration, không có Redis key dài hạn. Tài liệu này mô tả **state chạy trong RAM** của các thành phần và **shape JSON** truyền qua mạng.

---

## 1. Backend — `TypingRateLimiter` state

### 1.1 `TypingKey` (record)

```java
// chat-backend/src/main/java/com/example/chat/chat/typing/TypingRateLimiter.java
public record TypingKey(String userId, String dmKey) {}
```

- `userId` — id user phát tín hiệu (caller của REST endpoint).
- `dmKey` — kết quả `ChannelNames.dmKey(userId, peerId)` để chắc chắn `(A→B)` và `(B→A)` xài cùng bucket nhưng theo userId thì tách (A spam không ảnh hưởng quota của B).

### 1.2 Bucket map

```java
final Map<TypingKey, Instant> lastEmit = new ConcurrentHashMap<>();
final Duration minInterval = Duration.ofSeconds(2);   // từ AppProperties.Typing.debounceSeconds

public boolean tryAcquire(TypingKey key, Instant now) {
    Instant prev = lastEmit.get(key);
    if (prev != null && Duration.between(prev, now).compareTo(minInterval) < 0) {
        return false;          // còn trong cửa sổ debounce
    }
    lastEmit.put(key, now);
    return true;
}
```

- **Concurrency**: `ConcurrentHashMap` đủ; không cần `compute()` atomic vì 2 publish race nhau trong < 1ms được phép — kết quả vẫn là "1 publish trong cửa sổ 2s" (đúng SC-006).
- **Janitor**: `@Scheduled(fixedDelay = 60_000L)` quét `lastEmit.entrySet().removeIf(e -> now - e.getValue() > 60s)`. Không cần TTL precise.
- **Memory bound**: giả sử pessimistic 10k cặp active typing → 10k entries × ~80 bytes = ~800 KB. An toàn.

### 1.3 Lifecycle

| Sự kiện | Bucket map state |
|---|---|
| User A gõ lần đầu → POST /typing với peer B | `put((A, dmKey(A,B)), now)` → trả `true` |
| A gõ tiếp trong 1s | `tryAcquire` thấy < 2s → trả `false`, không update |
| 2.5s sau A gõ tiếp | `tryAcquire` ≥ 2s → `put((A, dmKey(A,B)), now)` → trả `true` |
| Janitor chạy 60s sau khi A ngừng | Entry `(A, dmKey(A,B))` bị xoá |

---

## 2. Frontend — `TypingNotifier` state

### 2.1 State class

```dart
// chat_frontend/lib/features/chat/state/typing_notifier.dart
class TypingState {
  final Set<String> userIds;      // ai đang gõ trong DM hiện tại
  final int version;              // tăng mỗi mutation để Riverpod re-build
  const TypingState({this.userIds = const {}, this.version = 0});
}
```

Tách `version` để Riverpod (provider phụ thuộc `Equatable` của `Set`) re-build chính xác cả khi set rỗng → rỗng (vd: clearAll trong khi đang rỗng).

### 2.2 Mutations

| Method | Hành vi |
|---|---|
| `onTypingEvent(String userId, int ts)` | Nếu `userId == myId`: bỏ qua (FR-005). Nếu khác: add userId vào set + reset `Timer(3s)` cho userId — khi fire: remove |
| `onMessageReceived(String fromUserId)` | Remove userId + cancel timer cho fromUserId ngay (FR-004) |
| `onCentrifugoStateChanged(CentrifugoState s)` | Nếu `s != connected`: clear set + cancel all timers (FR-009) |
| `disposeChannel()` | Cancel all timers + clear (chuyển DM hoặc out của ChatScreen) |

### 2.3 Timer map

```dart
final Map<String, Timer> _timers = {};
```

- 1 timer / userId. Khi nhận event mới cho cùng userId, **cancel timer cũ + start mới** (reset).
- Khi remove user, cancel timer của user đó.
- Khi dispose, loop cancel hết.

### 2.4 State diagram cho 1 user X

```
       ┌─────────────────────────────────────────────────────────────────┐
       │                                                                 │
       │            [event typing X]                                     │
       │            ┌────────┐                                           │
       │            │        │                                           ▼
   IDLE (X ∉ set) ─►│ TYPING │── timer 3s fired ─────────────────────► IDLE
       ▲            │ (X ∈ set)                                          ▲
       │            └─────────────────────────────────────┐              │
       │                  │                               │              │
       │                  │ [event typing X]              │              │
       │                  └─reset timer 3s───────────┐    │              │
       │                                              │   │              │
       │                  [message từ X về]           │   │              │
       │                  [or state ≠ connected]──────┘   │              │
       │                  remove X, cancel timer          │              │
       └──────────────────────────────────────────────────┘              │
                          [or dispose channel: clear all] ───────────────┘
```

### 2.5 Provider wiring

```dart
// chat_frontend/lib/features/chat/state/typing_notifier.dart
final typingNotifierProvider = StateNotifierProvider.family<TypingNotifier, TypingState, String>(
  (ref, channel) {
    final myId = ref.watch(currentUserIdProvider);
    return TypingNotifier(myId: myId)
      ..listenCentrifugo(ref.watch(centrifugoServiceProvider).stateStream);
  },
);
```

`family` theo `channel` để 2 DM mở cùng lúc trong 2 ChatScreen (rare nhưng có thể split-view) không leak state cho nhau (FR-010).

---

## 3. Network — Payload Centrifugo (kênh `typing:dm:*`)

### 3.1 Schema

```json
{
  "type": "typing",
  "userId": "u001",
  "ts": 1716000000000
}
```

| Field | Type | Required | Source | Note |
|---|---|---|---|---|
| `type` | string | yes | server set | Luôn là `"typing"`; client fan-out theo field này |
| `userId` | string | yes | server set từ caller JWT | KHÔNG để client gửi (chống giả mạo) |
| `ts` | number (epoch ms) | yes | server set `Instant.now().toEpochMilli()` | Optional cho client (tie-break edge case) |

### 3.2 Channel

| Loại | Format | Ví dụ |
|---|---|---|
| Typing DM | `typing:dm:{minId}_{maxId}` | `typing:dm:u001_u002` |

Quy ước `minId_maxId`: sắp xếp 2 userId theo `compareTo` để A↔B và B↔A xài cùng kênh.

### 3.3 Producer / Consumer

| Vai trò | Ai | Khi nào |
|---|---|---|
| Producer | Backend (`TypingService.publish`) | Khi `TypingRateLimiter.tryAcquire` trả true |
| Consumer | Frontend (`CentrifugoService.subscribeDm` mở rộng hoặc `subscribeTyping`) | Khi mở ChatScreen của DM tương ứng |

---

## 4. REST contract (input/output)

### 4.1 Endpoint

```
POST /api/chat/dm/{peerId}/typing
Authorization: Bearer <jwtApp>
Content-Type: application/json
Body: <empty>
```

### 4.2 Server xử lý (logic, không phải code)

```
1. AuthFilter ← Bearer token → userId = caller; nếu invalid → 401 ApiError(UNAUTHORIZED)
2. if peerId == userId → 400 ApiError(BAD_REQUEST, "Cannot send typing to self")
3. if !userRepository.existsById(peerId) → 404 ApiError(NOT_FOUND, "Peer not found")
4. key = (userId, ChannelNames.dmKey(userId, peerId))
5. if !rateLimiter.tryAcquire(key, Instant.now()) → log INFO "drop" → return 204 (im lặng)
6. payload = TypingEventPayload(type="typing", userId=userId, ts=System.currentTimeMillis())
7. channel = "typing:dm:" + ChannelNames.dmKey(userId, peerId)
8. centrifugoClient.publish(channel, payload).subscribe(); (fire-and-forget — không block response)
9. return 204
```

Bước 8 fire-and-forget OK vì:
- Lỗi publish (Centrifugo down) không nên block UX gõ. Log error là đủ.
- `CentrifugoClient.publish` trả `Mono<Map>`; `subscribe()` ở subscriber rỗng để trigger.

### 4.3 Response

| Case | Status | Body |
|---|---|---|
| Happy (publish) | 204 No Content | (empty) |
| Drop bởi rate-limit | 204 No Content | (empty) |
| 401 (auth) | 401 | `ApiError(error=UNAUTHORIZED, message=...)` |
| 400 (self) | 400 | `ApiError(error=BAD_REQUEST, message="Cannot send typing to self")` |
| 404 (peer) | 404 | `ApiError(error=NOT_FOUND, message="Peer not found")` |

---

## 5. Config

### 5.1 Backend `application.yml` (default)

```yaml
app:
  typing:
    debounce-seconds: 2          # server rate-limit window
    client-timeout-seconds: 3    # gợi ý cho FE; FE có thể hardcode hoặc fetch
```

### 5.2 Centrifugo `config.json` — thêm vào `channel.namespaces`

```jsonc
{
  "name": "typing",
  "allow_subscribe_for_client": true,
  "allow_publish_for_client": false,
  "presence": false,
  "join_leave": false,
  "history_size": 0,
  "history_ttl": "0s",
  "allow_history_for_client": false,
  "allow_presence_for_client": false,
  "force_recovery": false
}
```

---

## 6. Không có gì sau đây

Để chốt scope:
- ❌ Không có bảng Postgres mới
- ❌ Không có Flyway migration
- ❌ Không có Redis key
- ❌ Không có Centrifugo presence/history-based recovery
- ❌ Không có message persistent của event typing
- ❌ Không có audit log của typing
- ❌ Không có analytics event (sẽ thêm khi có infra)
