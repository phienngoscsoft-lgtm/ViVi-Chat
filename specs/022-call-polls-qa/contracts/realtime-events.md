# Contract — Realtime Events (Centrifugo)

Sự kiện poll/Q&A phát qua **Outbox → Centrifugo** tới kênh `system:{userId}` của **từng participant** trong cuộc gọi (R2), tái dùng cơ chế `CallLifecycleService.publishCallStatus`. Khách được mời (không sub kênh hội thoại) vẫn nhận vì luôn sub `system:` của chính họ (SC-004).

## Envelope (versioned)

```json
{
  "v": 1,
  "type": "call.poll.opened | call.poll.results | call.poll.closed | call.qa.created | call.qa.updated",
  "callId": "call_...",
  "ts": 1700000000,
  "payload": { }
}
```

- `v`: version schema, để tiến hoá không phá client cũ.
- Client **khử trùng** theo khoá tự nhiên (`payload.id` của poll/question) + so trạng thái, vì Outbox là *at-least-once*.
- Giao hàng **reliable** (khác reactions/giơ tay GĐ1 đi qua data channel lossy) — poll/Q&A cần toàn vẹn.

## Payload theo type

### `call.poll.opened`
```json
{ "id": "cpoll_...", "question": "…", "type": "single", "closed": false,
  "options": [ { "optionId": "cpopt_...", "text": "9h", "voteCount": 0 } ] }
```
→ Client mở/nhắc poll cho người dùng.

### `call.poll.results`
```json
{ "id": "cpoll_...", "closed": false,
  "options": [ { "optionId": "cpopt_...", "text": "9h", "voteCount": 3 } ] }
```
→ Client cập nhật số phiếu tổng hợp (SC-002).

### `call.poll.closed`
```json
{ "id": "cpoll_...", "closed": true,
  "options": [ { "optionId": "cpopt_...", "text": "9h", "voteCount": 3 } ] }
```
→ Client khoá vote, hiển thị kết quả cuối. Cũng phát khi auto-close lúc call kết thúc (R4).

### `call.qa.created`
```json
{ "id": "cq_...", "text": "…", "askerId": "u_...", "answered": false,
  "upvoteCount": 0, "createdAt": 1700000000 }
```

### `call.qa.updated`
```json
{ "id": "cq_...", "answered": true, "upvoteCount": 5 }
```
→ Dùng chung cho đổi trạng thái đã trả lời và thay đổi số upvote (SC-006). Client tự cập nhật `upvotedByMe` theo hành động của chính mình.

## Không dùng LiveKit data channel
Poll/Q&A **không** đi qua data channel (dành cho reaction/giơ tay ephemeral ở GĐ1). Lý do: cần bền + toàn vẹn → phải qua backend/Outbox (D2, R2).
