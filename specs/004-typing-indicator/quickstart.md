# Quickstart — Typing Indicator (004)

**Feature**: [spec.md](./spec.md) — **Plan**: [plan.md](./plan.md) — **Phase 1 output**.

Kịch bản thủ công để verify từng user story sau khi implement. Mỗi mục bám theo Acceptance Scenarios của spec.

## Tiền đề

1. Chạy `make up` (Centrifugo + Postgres + Redis lên).
2. Cập nhật `centrifugo-config/config.json` thêm namespace `typing` (xem [data-model.md §5.2](./data-model.md)). Restart `make down && make up`.
3. Chạy backend: `make backend`. Kiểm tra log không có error khi load `AppProperties.Typing`.
4. Chạy frontend: `make frontend` (Chrome).
5. Có sẵn 3 user dev đã đăng ký: `alice`, `bob`, `carol` (mật khẩu `secret123`). Nếu chưa, đăng ký qua UI hoặc:
   ```bash
   for u in alice bob carol; do
     curl -X POST localhost:8080/api/auth/register \
       -H 'Content-Type: application/json' \
       -d "{\"username\":\"$u\",\"password\":\"secret123\"}"
   done
   ```

## US1 — Nhìn thấy đối phương đang soạn (P1)

**Setup**: Mở 2 cửa sổ trình duyệt (hoặc 1 thường + 1 incognito), login `alice` ở cửa sổ 1 và `bob` ở cửa sổ 2. Mỗi bên mở DM với người kia.

### AS-1: A gõ → B thấy chỉ báo trong < 1s

1. Đứng ở `bob` (cửa sổ 2), chuẩn bị bấm bấm giờ.
2. Ở cửa sổ 1 (`alice`), gõ vào ô soạn tin một ký tự (ví dụ "h").
3. **Kỳ vọng**: trong **dưới 1 giây**, cửa sổ 2 hiển thị "alice đang soạn tin..." (text + animation 3 chấm) ngay trên `MessageComposer`.
4. ✅ PASS nếu thấy chỉ báo < 1s. ❌ FAIL nếu > 1s hoặc không xuất hiện.

### AS-2: A gõ liên tục → chỉ báo không nháy

1. Tiếp tục từ AS-1.
2. Ở `alice`, gõ liên tục 10 giây (ví dụ "hello world this is a typing test").
3. **Kỳ vọng**: chỉ báo ở `bob` **hiển thị liên tục**, không biến mất rồi xuất hiện lại (kiểm tra bằng mắt + DevTools network thấy ≤ 5 request `/api/chat/dm/bob/typing` trong 10s).
4. ✅ PASS nếu không nháy + số request ≤ 5 (debounce ~2s + client-side jitter).

### AS-3: User thứ 3 không nhận tín hiệu

1. Mở cửa sổ thứ 3, login `carol`, mở **bất kỳ** DM của `carol` (ví dụ với `bob`).
2. Quay lại `alice`, gõ tiếp.
3. **Kỳ vọng**: cửa sổ 3 (`carol`) **không** hiển thị bất kỳ chỉ báo nào.
4. Xác nhận thêm bằng DevTools network của cửa sổ 3 — không có frame Centrifugo `typing:dm:alice_bob`.
5. ✅ PASS.

---

## US2 — Chỉ báo tự ẩn đúng lúc (P1)

### AS-1: A ngưng → chỉ báo ẩn trong 3-5s

1. Setup như US1 (cả `alice` và `bob` đang mở DM của nhau).
2. `alice` gõ "đang gõ thử" rồi **để yên** ô soạn (không gửi).
3. Bấm giờ từ lúc ngưng gõ.
4. **Kỳ vọng**: chỉ báo ở `bob` ẩn trong khoảng **3-5 giây**.
5. ✅ PASS nếu trong dải; ❌ FAIL nếu < 2s (nháy) hoặc > 6s (kẹt).

### AS-2: A gửi tin → chỉ báo ẩn ngay, không khoảng treo

1. `alice` gõ "xin chào" và nhấn Enter để gửi.
2. **Kỳ vọng**: ở `bob`, chỉ báo "alice đang soạn" **biến mất cùng lúc hoặc trước** khi tin "xin chào" hiển thị trong khung chat. Không có khoảng "đang soạn + tin đã hiển thị" cùng lúc.
3. Quay video 1s nếu cần kiểm tra chính xác.
4. ✅ PASS.

### AS-3: Mất kết nối → chỉ báo ẩn ngay

1. Setup chỉ báo đang hiển thị ở `bob` (alice đang gõ).
2. Tắt mạng cửa sổ `bob` (DevTools → Network → "Offline") hoặc kill Centrifugo: `docker compose -f docker-compose.dev.yml stop centrifugo`.
3. **Kỳ vọng**: trong ≤ 2s, chỉ báo ẩn ở `bob`; banner "Disconnected" hiển thị (đã có sẵn).
4. Bật lại mạng — chỉ báo **không** restore tự động; chỉ xuất hiện nếu `alice` gõ tiếp.
5. ✅ PASS.

### AS-4: A xóa hết text → chỉ báo timeout

1. `alice` gõ "hello", chỉ báo hiện ở `bob`.
2. `alice` xóa hết text trong ô soạn nhưng **không gửi**.
3. **Kỳ vọng**: chỉ báo ở `bob` vẫn còn cho tới khi timeout 3-5s (không yêu cầu ẩn ngay khi text rỗng).
4. ✅ PASS.

---

## US3 — Tách biệt theo cuộc trò chuyện (P2)

### AS-1: D gõ ở DM khác không ảnh hưởng DM đang mở

1. Login 3 user `alice`, `bob`, `carol` ở 3 cửa sổ.
2. `bob` mở DM với `alice`.
3. `carol` mở DM với `bob` và gõ vào ô soạn của DM đó.
4. **Kỳ vọng**: cửa sổ `bob` đang ở màn DM với `alice` → **không** hiển thị bất kỳ chỉ báo nào liên quan tới `carol`.
5. `alice` gõ — `bob` thấy "alice đang soạn" như bình thường.
6. ✅ PASS.

### AS-2: Chuyển DM → chỉ báo cũ ẩn, chỉ báo mới hiện

1. `alice` đang gõ trong DM với `bob` → cửa sổ `bob` thấy "alice đang soạn".
2. `bob` chuyển sang DM với `carol` (nhấn từ conversations list).
3. **Kỳ vọng**: màn DM mới của `bob` (với `carol`) không có chỉ báo "alice đang soạn".
4. `carol` gõ → `bob` thấy "carol đang soạn".
5. ✅ PASS.

---

## Smoke test — không regression

Sau khi xong 3 US trên, chạy lại:

1. **Gửi/nhận tin nhắn cơ bản**: gửi 10 tin qua lại — không lệch, không trễ.
2. **Reaction**: thả reaction trên 3 tin — không bị ảnh hưởng.
3. **Pin/Unpin**: pin 1 tin, banner cập nhật bình thường.
4. **Recall**: recall 1 tin gần nhất — placeholder hiện đúng.
5. **History recovery**: F5 cửa sổ `bob` — history tin cũ hiển thị, không có "ghost typing event" cũ replay (vì namespace `typing` history_size=0).

Nếu mọi mục trên **PASS** → feature đạt SC-007 (không regression).

---

## Backend health-check

Chạy nhanh trong terminal:

```bash
# 1. Endpoint sống
curl -i -X POST localhost:8080/api/chat/dm/<peerUserId>/typing \
  -H "Authorization: Bearer $JWT_OF_CALLER"
# → 204 No Content

# 2. Rate-limit
for i in {1..10}; do
  curl -s -o /dev/null -w "%{http_code}\n" \
    -X POST localhost:8080/api/chat/dm/<peerUserId>/typing \
    -H "Authorization: Bearer $JWT_OF_CALLER"
done
# → 10 dòng 204; check log backend thấy ~9 dòng INFO "drop bởi rate-limit"

# 3. Self
curl -i -X POST localhost:8080/api/chat/dm/<callerSelfUserId>/typing \
  -H "Authorization: Bearer $JWT_OF_CALLER"
# → 400 BAD_REQUEST

# 4. Peer không tồn tại
curl -i -X POST localhost:8080/api/chat/dm/u_xxxxxxxx_not_exist/typing \
  -H "Authorization: Bearer $JWT_OF_CALLER"
# → 404 NOT_FOUND

# 5. Thiếu token
curl -i -X POST localhost:8080/api/chat/dm/<peerUserId>/typing
# → 401 UNAUTHORIZED
```

---

## Definition of Done (checkpoint)

- [ ] Backend: `TypingController`, `TypingService`, `TypingRateLimiter`, `TypingDtos` đầy đủ; `AppProperties.Typing` thêm; namespace Centrifugo `typing` config xong.
- [ ] Frontend: `TypingRepository`, `TypingNotifier`, `TypingIndicator` widget, `MessageComposer.onTyping`, `chat_screen.dart` wire xong; `centrifugo_service.dart` thêm `ChatTypingEvent`.
- [ ] Test: `TypingRateLimiterTest` + `TypingControllerIT` + 2 widget test FE — tất cả xanh.
- [ ] Tài liệu: `docs-app-chat/api.md`, `centrifugo-integration.md`, `roadmap.md` cập nhật.
- [ ] Manual: 3 US (P1+P1+P2) + smoke + backend health-check đều ✅.
- [ ] Code format: `cd chat_frontend && dart format .` xanh; `cd chat-backend && mvn -DskipTests package` xanh; không secret commit.
