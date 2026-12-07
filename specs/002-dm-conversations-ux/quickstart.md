# Quickstart: DM Conversations & User Discovery (Feature 002)

**Date**: 2026-05-16 | **Status**: Phase 1 complete

File này map 2 user story P1 trong [spec.md](./spec.md) thành kịch bản chạy thực tế trên local — vừa làm acceptance test thủ công, vừa làm "definition of done UX" cho stage `/speckit-implement`.

---

## 0. Yêu cầu môi trường

```bash
make up                   # docker compose: centrifugo + postgres + redis (+ minio)
make backend              # spring-boot run, port 8080
make frontend             # flutter run -d chrome, port 5000 (mặc định flutter web)
```

Đảm bảo trước:
- DB `chat` đã được Flyway tạo (V1__init.sql chạy lần đầu).
- Centrifugo + Postgres healthcheck xanh: `docker ps`.
- HMAC secret backend ↔ Centrifugo khớp (xem [setup.md](../../docs-app-chat/setup.md) — vấn đề đã gặp ở bug fix gần nhất).

Tạo sẵn 2 user qua REST (chưa có chức năng "tạo user qua admin UI"):

```bash
curl -s -X POST http://localhost:8080/api/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"username":"alice","password":"secret123","displayName":"Alice Nguyễn"}'

curl -s -X POST http://localhost:8080/api/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"username":"bob","password":"secret123","displayName":"Bob Trần"}'
```

---

## 1. Story P1.1 — Bắt đầu cuộc trò chuyện đầu tiên (Alice tìm Bob)

### 1a. Acceptance qua UI

1. Mở browser → `http://localhost:5000` → Login với `alice / secret123`.
2. Sau khi login, được điều hướng tới màn `ConversationsScreen`. Vì Alice chưa có cuộc DM nào: **PHẢI** thấy:
   - Tiêu đề màn (vd "Hội thoại" / "Tin nhắn").
   - Empty state có dòng "Chưa có cuộc trò chuyện — Tìm bạn để bắt đầu".
   - Nút / FAB "Tìm bạn" (icon search hoặc text rõ ràng).
3. Tap nút "Tìm bạn" → vào `UserSearchScreen`.
4. Gõ vào ô tìm kiếm: `bo` → đợi 300ms → list kết quả hiển thị Bob (`@bob — Bob Trần`). Không hiển thị Alice (tự loại trừ).
5. Tap kết quả Bob → mở `ChatScreen` với appbar "Chat với Bob Trần".
6. Gõ "hello bob" vào input → tap Send.
7. Tin nhắn xuất hiện trong list ngay (do publication từ Centrifugo dội lại). Banner kết nối realtime phải ở trạng thái "connected" (không hiển thị banner cảnh báo nào).

### 1b. Acceptance qua API (smoke)

```bash
# 1. Login Alice → lấy token
ALICE_TOKEN=$(curl -s -X POST http://localhost:8080/api/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"alice","password":"secret123"}' | jq -r .token)

# 2. Tìm "bo"
curl -s -H "Authorization: Bearer $ALICE_TOKEN" \
  'http://localhost:8080/api/users/search?q=bo' | jq

# Expected: items có Bob (id=u_..., username=bob, displayName="Bob Trần"); KHÔNG có Alice.

# 3. Lưu peerId của Bob
BOB_ID=$(curl -s -H "Authorization: Bearer $ALICE_TOKEN" \
  'http://localhost:8080/api/users/search?q=bo' | jq -r '.items[0].id')

# 4. Gửi tin
curl -s -X POST "http://localhost:8080/api/chat/dm/$BOB_ID/messages" \
  -H "Authorization: Bearer $ALICE_TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{"text":"hello bob","clientMessageId":"smoke-1"}' | jq

# Expected: response có id="m_...", from=<alice>, to=<bob>, text="hello bob", clientMessageId="smoke-1".

# 5. Retry idempotency
curl -s -X POST "http://localhost:8080/api/chat/dm/$BOB_ID/messages" \
  -H "Authorization: Bearer $ALICE_TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{"text":"hello bob","clientMessageId":"smoke-1"}' | jq

# Expected: response có CÙNG "id" với bước 4 (không tạo tin mới).
```

### 1c. Edge cases cần verify

| Kịch bản | Kỳ vọng |
|----------|---------|
| `?q=` (rỗng) | 400 `validation_error` |
| `?q=   ` (chỉ space) | 400 `validation_error` |
| `?q=<65 ký tự>` | 400 `validation_error` |
| `?q=%` (wildcard) | KHÔNG match all; trả kết quả như khi tìm literal `%` (thường rỗng) |
| Không gửi Authorization | 401 `unauthorized` |
| `/api/chat/dm/<aliceId>/messages` từ Alice (self-DM) | 400 `invalid_peer` |
| `/api/chat/dm/u_doesnotexist/messages` | 404 `not_found` |

---

## 2. Story P1.2 — Quay lại, danh sách hội thoại hiển thị đúng (Alice xem lại)

### 2a. Setup dữ liệu

Sau khi Alice đã gửi tin cho Bob (story P1.1) và optionally cho Carol/Dave (đăng ký thêm 2 user):

```bash
# Tạo carol, dave như alice/bob ở trên
# Alice gửi cho carol, dave với thời gian khác nhau
```

### 2b. Acceptance qua UI

1. Logout (nếu có), login lại Alice → vào `ConversationsScreen`.
2. List PHẢI hiển thị 3 item (Bob / Carol / Dave) sắp xếp theo thời gian tin nhắn cuối giảm dần.
3. Mỗi item PHẢI có:
   - Display name của peer (hoặc bổ sung `@username` nếu trùng).
   - Trích đoạn tin nhắn cuối, cắt ngắn nếu dài.
   - Tiền tố "Bạn: " nếu tin cuối là của Alice; bỏ trống tiền tố nếu tin cuối là của peer (FR-017).
4. Tap một item → vào `ChatScreen` với đúng peer; lịch sử tin nhắn load sẵn.
5. Quay lại list (back) → thứ tự không thay đổi (snapshot, theo clarification Q3).

### 2c. Acceptance qua API

```bash
curl -s -H "Authorization: Bearer $ALICE_TOKEN" \
  'http://localhost:8080/api/conversations' | jq

# Expected:
# {
#   "items": [
#     { "conversationId": "c_...", "peer": { "id": "...", "username": "carol", ... },
#       "lastMessage": { "text": "...", "ts": <newest>, "senderIsMe": true|false } },
#     { ... bob ... },
#     { ... dave ... }
#   ]
# }
# Order: ts giảm dần.
```

### 2d. Edge cases cần verify

| Kịch bản | Kỳ vọng |
|----------|---------|
| User mới đăng nhập lần đầu (chưa có cuộc DM nào) | `items: []`, UI hiển thị empty state |
| Tạo hội thoại nhưng chưa gửi tin nào (chỉ có thể xảy ra nếu seed thủ công) | KHÔNG xuất hiện trong list (FR-011) |
| Không gửi Authorization | 401 |
| Tin nhắn cuối dài > 200 ký tự | Trường `lastMessage.text` bị cắt ở server (đúng 200 ký tự, không kèm "...") |

---

## 3. Definition of Done — Tích sau khi `/speckit-implement` hoàn tất

- [ ] `mvn test` xanh — gồm `DmControllerIT`, `ConversationsControllerIT`, `UserSearchControllerIT`, `UserSearchServiceTest`.
- [ ] `flutter test` xanh — gồm widget test `conversations_screen_test.dart`, `user_search_screen_test.dart`, repository test cho `listConversations` + `searchUsers`.
- [ ] Script bash ở mục 1b và 2c chạy thành công với output đúng kỳ vọng.
- [ ] UI flow ở mục 1a và 2b thực hiện được trên Chrome.
- [ ] Edge cases ở 1c và 2d đều verify đúng kết quả.
- [ ] `docs-app-chat/api.md` có section cho 2 endpoint mới với cùng style như section auth hiện hữu.
- [ ] `docs-app-chat/roadmap.md` đã tick "GĐ 2 — Lưu lịch sử Postgres (xong sườn)" + thêm dòng cho 2 endpoint mới ở GĐ 1.
- [ ] Branch `002-dm-conversations-ux` chứa các commit theo Conventional Commits (`feat(conversations): ...`, `feat(user-search): ...`, `test(dm): ...`, `docs(api): ...`).
