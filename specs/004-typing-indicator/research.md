# Research: Typing Indicator (004)

**Feature**: [spec.md](./spec.md) — **Plan**: [plan.md](./plan.md)

Tài liệu Phase 0 — chốt các quyết định kỹ thuật quan trọng để mở khoá Phase 1 (design + contract). Mỗi mục theo format: **Decision → Rationale → Alternatives considered**.

---

## R1. Vận chuyển: Centrifugo namespace riêng cho typing

**Decision**: Tạo namespace **`typing`** trong `centrifugo-config/config.json` với cấu hình:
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
Kênh: `typing:dm:{minId}_{maxId}` (cùng quy tắc thứ tự `min_max` với `chat:dm:*`).

**Rationale**:
- Typing là fire-and-forget. Mọi cấu hình "ghi nhớ" (history, presence, join/leave, recovery) đều không có giá trị mà còn gây tác dụng phụ — đặc biệt `force_recovery: true` của namespace `chat` sẽ replay typing cũ khi reconnect → kẹt indicator.
- Tách namespace giúp ops dễ phân biệt traffic; nếu sau này cần đo riêng "typing volume" trên admin Centrifugo, chỉ cần filter theo prefix kênh.
- `allow_publish_for_client: false` đồng nhất với `chat` — giữ server-authoritative để rate-limit + bảo mật tin cậy.

**Alternatives considered**:
- (a) **Dùng chung kênh `chat:dm:*`**: rớt vì sẽ "ô nhiễm" history (mỗi typing là 1 entry history trong 24h), và force_recovery sẽ re-emit khi reconnect.
- (b) **Subchannel `chat:dm:<id>/typing`**: Centrifugo không hỗ trợ subchannel; phải dùng prefix khác.
- (c) **Cho client publish trực tiếp** (`allow_publish_for_client: true`): rớt vì mất rate-limit tin cậy + khó audit + dễ bị abuse khi client compromise.

---

## R2. Payload event Centrifugo

**Decision**: JSON đơn giản, không có `state`:
```json
{ "type": "typing", "userId": "<senderId>", "ts": 1716000000000 }
```

**Rationale**:
- `type: "typing"` để client fan-out theo sealed `ChatEvent` hiện có (giống `message` / `reaction` / `message.recalled` / `pin`).
- `userId` để client filter `userId != myId` (FR-005) và để hiển thị label "X đang soạn..." (giai đoạn 2 sẽ join với user name).
- `ts` để client tie-break nếu nhận event cũ qua mạng chậm (mặc dù namespace không recovery, mạng chậm vẫn có thể ra-of-order).
- Không cần `state: "start|stop"`: timeout 3s phía nhận xử lý "stop" ngầm; gửi "stop" tường minh thêm complexity mà không thêm UX.

**Alternatives considered**:
- (a) `{type, userId, conversationId, state: "typing"|"stopped", ts}` — phức tạp hơn, server phải biết khi nào "stopped" (focus blur / clear text / disconnect) → 3 luồng tín hiệu, dễ sai.
- (b) Thêm `previewText` (như Slack hiển thị mấy ký tự đầu): KHÔNG — vi phạm privacy (peer có thể thấy text khi A chưa định gửi); spec không yêu cầu.

---

## R3. Debounce phía gửi + Rate-limit phía server

**Decision**: 
- **Client debounce**: mỗi lần `onChanged` trên `TextField`, chỉ gọi `repository.sendTyping(peerId)` nếu **đã ≥ 2 giây** từ lần gọi cuối cho cùng peer (giữ `Map<peerId, DateTime>` trong `ChatScreen` state hoặc trong notifier).
- **Server rate-limit**: `TypingRateLimiter` in-memory `ConcurrentHashMap<TypingKey, Instant>` với `TypingKey = (userId, dmKey)`; `tryAcquire(key, now)` trả `true` nếu chưa có entry hoặc `now - lastTs >= 2s`; nếu `true` thì update entry. Janitor task scheduled (`@Scheduled(fixedDelay = 60_000)`) xoá entry > 60s để không leak memory với user spam channel rồi đi.

Cùng ngưỡng 2s ở 2 phía để hành vi nhất quán.

**Rationale**:
- Client debounce → giảm 95% lưu lượng (FR-002, SC-006). Server rate-limit → safety net cho client xấu / multi-device cùng spam.
- In-memory đủ vì backend giai đoạn 1 chạy 1 instance (xem `docker-compose.dev.yml`). Nếu scale ngang sau này, chuyển sang Redis với `SETNX + EXPIRE 2s` hoặc Bucket4j.
- Janitor period 60s: trade-off RAM (giả sử 10k cặp typing active = ~1MB) vs CPU sweep cost (10k entries × 1 instant compare = vài ms).

**Alternatives considered**:
- (a) **Bucket4j**: over-engineered cho 1 quy tắc đơn giản; thêm dependency nặng.
- (b) **Redis SETNX**: cần Redis sẵn (có trong compose) nhưng thêm 1 round-trip per call — không cần khi single instance.
- (c) **Token bucket trên client thôi, bỏ server-side**: rớt vì FR-008 yêu cầu server bảo vệ trước client xấu.
- (d) **Janitor mỗi 10s**: phí CPU không đáng; 60s là đủ.

---

## R4. Timeout ẩn indicator phía nhận

**Decision**: **3 giây** (cấu hình qua `app.typing.client-timeout-seconds=3`, đẩy xuống FE qua `/api/centrifugo/token` response hoặc embed cứng — giai đoạn này embed cứng client-side const, plumb qua config khi A/B).

`TypingNotifier`:
- Khi nhận `ChatTypingEvent(userId=X)`: 
  1. Add X vào `Set<String> typingUserIds`
  2. Reset/start `Timer(3s)` cho X — khi fire: remove X khỏi set + cancel timer.
- Khi nhận `ChatMessageEvent(from=X)`: remove X ngay (FR-004).
- Khi `CentrifugoState != connected`: clear all + cancel all timers (FR-009).

**Rationale**:
- 3s là điểm cân giữa "đối phương vẫn đang gõ thật" (server rate-limit 2s + jitter mạng ~500ms → cứ ~2.5s có event mới) và "đối phương đã đi" (3s trễ trong cảm nhận là chấp nhận được). Mặc định Messenger/Telegram/Zalo cũng ở dải này.
- 3s ≥ debounce 2s → indicator không nháy khi đối phương gõ liên tục (event đến trước khi timer fire).

**Alternatives considered**:
- (a) **5s**: an toàn hơn (không nháy ngay cả khi mạng jitter 2.5s) nhưng cảm giác "kẹt" khi đối phương đã đi.
- (b) **2s**: nháy khi mạng chậm.
- (c) **Tính dynamic dựa vào RTT**: over-engineering.

---

## R5. "Tin được gửi" → ẩn indicator ngay

**Decision**: `TypingNotifier` lắng nghe **cùng stream `ChatEvent`** với `ChatScreen` (qua provider chia sẻ). Khi notifier nhận `ChatMessageEvent(from = X)`, gọi `_remove(X)` đồng bộ và cancel timer.

Không cần backend gửi event "typing.stop" — quy ước "message hiển thị ở receiver = sender đã ngừng gõ" là đủ và đơn giản hơn.

**Rationale**:
- Đảm bảo SC-003: "indicator ẩn cùng lúc hoặc trước khi tin mới hiển thị, không có khoảng treo" — vì cùng 1 stream → cùng 1 micro-task tick.
- Không phụ thuộc backend timing/order: nếu publish typing arrives sau message (rare edge case), notifier vẫn không add lại vì check stale timestamp? — KHÔNG kiểm tra: chấp nhận edge case rất hiếm để giữ code đơn giản. Worst case: indicator nháy 1 lần 3s rồi tự ẩn.

**Alternatives considered**:
- (a) Backend gửi event `typing.stop` cùng channel khi nhận `POST .../messages`: phức tạp + dễ race với message event.
- (b) Client side timer ngắn hơn (1s) khi gửi: phức tạp.

---

## R6. Mất kết nối realtime → ẩn indicator ngay

**Decision**: `TypingNotifier` subscribe `CentrifugoService.stateStream`. Khi state chuyển sang `disconnected` / `failed` / `connecting`, gọi `clearAll()` (clear set + cancel timers).

Khi state quay về `connected`, **không** restore — bắt đầu lại từ trạng thái rỗng.

**Rationale**: 
- FR-009: trạng thái không đáng tin → ẩn ngay. Restore không có nghĩa vì không có "current typing state" để hỏi (không persist).
- Đơn giản: 1 listener thêm trong notifier ctor + 1 case trong handler.

**Alternatives considered**: không có alternative thực sự — đây là behavior bắt buộc bởi FR-009.

---

## R7. Bảo mật & subscribe-token

**Decision**: Trong scope feature 004, **không** triển khai subscribe-token cho kênh `typing:*`. Chấp nhận rủi ro: user có JWT Centrifugo hợp lệ có thể subscribe **bất kỳ** kênh `typing:dm:*` và nghe lén tín hiệu typing của user khác.

Bù bằng: server-side bảo vệ ở layer REST — `TypingController` chỉ chấp nhận publish khi caller có JWT app + `peerId` tồn tại + `peerId != self`. User xấu **không thể giả mạo** ai đang gõ (vì publish chỉ qua server, server set `userId = caller.userId`).

Subscribe-token cho cả `chat:dm:*` và `typing:dm:*` sẽ tách thành feature riêng (đề xuất `005-channel-authorization`) làm chung 1 lần cho mọi kênh privacy-sensitive.

**Rationale**:
- Rủi ro typing-sniff thấp hơn rủi ro message-sniff (chỉ leak metadata "đang gõ", không leak nội dung). Nếu để feature 004 block chờ subscribe-token → kéo dài 1–2 sprint vô ích.
- Đồng bộ với mức bảo vệ hiện hữu của `chat:dm:*` (cũng chưa có subscribe-token).

**Alternatives considered**:
- (a) **Triển khai subscribe-token chung 004**: tăng scope ~2× (phải retrofit cả `chat:dm:*`), trễ release.
- (b) **Subscribe-token chỉ cho `typing:*`, để nguyên `chat:*`**: bất nhất, gây confusion ops.

**Risk register**: ghi vào `docs-app-chat/roadmap.md` mục "Bảo mật cần làm trước production" — subscribe-token cho mọi kênh `chat:*` + `typing:*`.

---

## R8. HTTP response khi rate-limit

**Decision**: `POST /api/chat/dm/{peerId}/typing` trả **204 No Content** ở mọi trường hợp thành công auth + peer hợp lệ, **bất kể** rate-limiter có cho publish hay không. Lỗi chỉ trả khi:
- 401: thiếu / sai token (qua AuthFilter).
- 404: `peerId` không tồn tại.
- 400: `peerId == self`.

Bị rate-limit → log INFO server-side (không spam ERROR) + trả 204 (im lặng drop).

**Rationale**:
- Client không cần phân biệt "publish thành công" vs "drop bởi rate-limit" — UX giống nhau.
- Tránh frontend phải catch 429 → thêm complexity cho 0 lợi.
- Log INFO + counter Micrometer (giai đoạn 2) đủ debug.

**Alternatives considered**:
- (a) **429 Too Many Requests**: chuẩn HTTP nhưng đẩy phức tạp xuống FE — phải catch + ignore. Net negative.
- (b) **202 Accepted** (publish thành công) vs **204 No Content** (drop): tinh tế nhưng cùng vấn đề (a).

---

## R9. Multi-tab / multi-device của cùng user

**Decision**:
- **Gửi**: Mỗi tab/device tự debounce client-side 2s; tab A và tab B cùng user X cùng gõ → server thấy 2 publish trong cùng cửa sổ 2s → rate-limiter chấp nhận 1, drop 1. Net: 1 publish / 2s / cặp `(userId, dmKey)` đúng như SC-006.
- **Nhận**: payload có `userId`. Client filter `if event.userId == myUserId: ignore` trước khi cập nhật notifier. Đảm bảo A không thấy chính A đang gõ trên tab khác (FR-005).

**Rationale**: Đơn giản, bao quát mọi tổ hợp tab/device.

**Alternatives considered**:
- (a) Backend track per-`deviceId` rate-limit (cho phép 2 publish/2s nếu 2 device khác nhau): không cần thiết, complexity gấp đôi.

---

## R10. Cập nhật tài liệu

**Decision**: Trong tasks của Phase 2, có 3 tasks doc:
1. `docs-app-chat/api.md` — thêm section "Typing" với endpoint POST + payload format.
2. `docs-app-chat/centrifugo-integration.md` — cập nhật bảng "Đặt tên kênh" thêm dòng `typing:dm:{minId}_{maxId}`; thêm section "Namespace typing" mô tả config; cập nhật ví dụ Flutter để bao gồm subscribe typing.
3. `docs-app-chat/roadmap.md` — tick "Typing: publish event typing vào kênh phụ" trong Giai đoạn 4; thêm dòng "Bảo mật cần làm trước production: subscribe-token cho mọi kênh `chat:*`, `typing:*`" vào mục đầu Giai đoạn 5/6 (hoặc backlog).

**Rationale**: tài liệu là tài sản — feature mới phải để lại dấu vết để đồng đội + Claude tương lai đọc xong là làm tiếp được.

---

## Tổng kết

10 quyết định trên đủ để khoá Phase 1. Không còn `NEEDS CLARIFICATION` nào trong Technical Context của plan. Sẵn sàng cho data-model + contracts.
