# Quickstart — Contact Card & More Menu (feature 012)

**Feature**: 012-contact-card-and-more-menu | **Date**: 2026-05-19

Manual e2e test sau khi implement xong. Mỗi bước ≤ 1 phút.

---

## Tiền đề

- `make up` + `make backend` đã chạy (Flyway apply V13 lần đầu khởi động sau merge).
- DB có ≥ 3 user (alice, bob, charlie) đã register.
- `make frontend` mở Chrome.

---

## Bước 1 — Mở menu "..." trong composer

1. Login alice ở Chrome (browser 1).
2. Mở DM với bob.
3. Focus composer, tap nút **"..."** trong action rail.
4. **Expected**: bottom sheet "Tuỳ chọn khác" mở ra, hiển thị 4 item:
   - **Gửi danh thiếp** (icon contact)
   - **Tin nhắn thoại** (icon mic)
   - **Vị trí** (icon location)
   - **Bình chọn** (icon poll)

---

## Bước 2 — Stub action (Tin nhắn thoại)

1. Trong sheet, tap **"Tin nhắn thoại"**.
2. **Expected**: snackbar "Tính năng đang phát triển" hiện ra ngắn; **sheet vẫn mở** để user còn lựa chọn khác.
3. Tap lần lượt **"Vị trí"** và **"Bình chọn"** → đều snackbar tương tự, sheet vẫn mở.

---

## Bước 3 — Gửi danh thiếp Charlie

1. Trong sheet, tap **"Gửi danh thiếp"**.
2. **Expected**: sheet đóng, app push fullscreen route `/pick-contact` với AppBar "Chọn danh thiếp" + search bar.
3. Gõ `cha` trong search bar.
4. **Expected**: list xuất hiện Charlie (alice không xuất hiện — exclude self qua backend).
5. Tap Charlie.
6. **Expected**: route pop, alice quay về DM với bob; trong vòng < 1s bubble contact card xuất hiện ở phía alice:
   - Avatar Charlie (lớn)
   - Display name "Charlie" (đậm)
   - `@charlie` (xám)
   - Button "Mở chat"

---

## Bước 4 — Bob nhận card realtime

1. Mở Chrome incognito (browser 2), login bob.
2. Mở DM với alice.
3. **Expected**: bubble card Charlie xuất hiện ở phía bob trong vòng 1.5s sau alice gửi (đã có sẵn từ bước 3, hoặc gửi lại nếu cần).
4. Render đầy đủ: avatar/name/username/button "Mở chat".

---

## Bước 5 — Tap "Mở chat" điều hướng

1. Bob tap nút **"Mở chat"** trên card.
2. **Expected**: app điều hướng tới route `/chat/<charlie-id>`; nếu bob chưa từng chat với Charlie → DM được auto-create; history rỗng (empty state); composer ready.
3. Back về DM với alice → card vẫn ở vị trí cũ.

---

## Bước 6 — Reload + history persist

1. Alice reload trang (F5).
2. Mở lại DM với bob.
3. **Expected**: history hiển thị card Charlie đúng vị trí thời gian, render đầy đủ thông tin.

---

## Bước 7 — Cross-cutting smoke

| Action | Expected |
|---|---|
| Hover card → tap reaction emoji | Reaction badge xuất hiện |
| Hover card → "Trả lời" | Quote panel hiện trên composer (snippet "[Danh thiếp]" hoặc tương tự) |
| Hover card → "Chuyển tiếp" → chọn user thứ 3 | Card Charlie xuất hiện ở DM mới với đúng snapshot info |
| Hover card → "..." → "Lưu vào tin nhắn quan trọng" | Card hiện trong màn Bookmarks |
| Hover card → "..." → "Thu hồi" | Bubble đổi "Tin nhắn đã thu hồi"; contact info ẩn |
| Hover card → "..." → "Xoá cho tôi" | Card ẩn khỏi alice, vẫn còn ở bob |

---

## Bước 8 — Error path

```bash
# Lấy token alice
ALICE_TOKEN=$(curl -s -X POST http://localhost:8080/api/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"alice","password":"secret123"}' | jq -r '.token')

# Gửi contact với userId không tồn tại → 400 INVALID_CONTACT
curl -s -X POST -H "Authorization: Bearer $ALICE_TOKEN" \
  -H 'Content-Type: application/json' \
  http://localhost:8080/api/chat/dm/<bobId>/messages \
  -d '{"contact":{"userId":"u_fake","username":"fake","displayName":"Fake"},"clientMessageId":"err-1"}' | jq .
# Expected: {"error":"INVALID_CONTACT", ...}

# Gửi vừa text vừa contact → 400 CONFLICTING_FIELDS
curl -s -X POST -H "Authorization: Bearer $ALICE_TOKEN" \
  -H 'Content-Type: application/json' \
  http://localhost:8080/api/chat/dm/<bobId>/messages \
  -d '{"text":"hi","contact":{"userId":"u_real","username":"x","displayName":"X"},"clientMessageId":"err-2"}' | jq .
# Expected: {"error":"CONFLICTING_FIELDS", ...}
```

---

## Bước 9 — Privacy verify

1. Trong DevTools Network tab khi gửi card:
2. **Expected**: request body chỉ chứa `{userId, username, displayName, avatarUrl?}` — KHÔNG có `email`, `phone`, `passwordHash`, hoặc field nhạy cảm khác.
3. Response từ `POST /messages` cũng chỉ chứa 4 field này trong `contact`.
4. History endpoint `GET /messages` cũng chỉ trả 4 field.

---

## Bước 10 — Defense-in-depth: tap "Mở chat" trên card chính mình

1. (Khó setup vì search đã exclude self) — test gián tiếp:
2. Gửi card từ alice cho bob (charlie).
3. Bob forward card đó cho alice trở lại.
4. Alice giờ thấy card có `contact.userId == aliceId`.
5. Alice tap "Mở chat".
6. **Expected**: KHÔNG điều hướng, snackbar "Đây là chính bạn" hiện ra.

---

## Troubleshooting

| Triệu chứng | Nguyên nhân | Cách xử lý |
|---|---|---|
| Tap "..." không mở sheet | `onMore` callback chưa wire | Kiểm tra `MessageComposer.onMore` trong `chat_screen.dart` |
| Sheet mở nhưng "Gửi danh thiếp" disable | `onPickContact` null | Kiểm tra wiring chat_screen.dart |
| Modal `/pick-contact` không pop | Navigator stack mismatch | Verify `go_router` config + use `Navigator.of(context).pop(user)` |
| Card render thiếu avatar | `avatarUrl` null + AvatarWithPresence fallback fail | Verify seed-based avatar |
| 400 INVALID_CONTACT khi gửi valid user | userId encoding sai | Log request body, verify UserSummary.id |
| "Mở chat" tap không điều hướng | `go_router` chưa register route hoặc `contact.userId` mismatch caller | Kiểm tra FR-015 defense + router config |

---

## Reference

- Spec: [spec.md](spec.md)
- Plan: [plan.md](plan.md)
- Data model: [data-model.md](data-model.md)
- API contract: [contracts/contact-api.yaml](contracts/contact-api.yaml)
- Roadmap (sau khi tick): [../../docs-app-chat/roadmap.md](../../docs-app-chat/roadmap.md)
