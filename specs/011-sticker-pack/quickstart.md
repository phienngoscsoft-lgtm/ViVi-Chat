# Quickstart — Sticker Pack (feature 011)

**Feature**: 011-sticker-pack | **Date**: 2026-05-18

Tài liệu nhanh để dev mới checkout repo có thể chạy + verify feature trong < 10 phút.

---

## Tiền đề

- Đã hoàn tất setup local theo [docs-app-chat/setup.md](../../docs-app-chat/setup.md): Postgres + Redis + Centrifugo + MinIO đang chạy qua `make up`.
- Đã chạy `make backend` (Spring Boot :8080) ít nhất 1 lần trước (Flyway sẽ apply migration V12 lần khởi động sau).
- Đã có ≥2 user trong DB (vd dùng `make ui` hoặc API `/api/auth/register` tạo `alice` và `bob`).

---

## Bước 1 — Seed sticker assets (chạy 1 lần)

```bash
# Chuẩn bị asset (CC0 hoặc tự vẽ), đặt vào:
#   scripts/sticker-assets/cuteness/sticker-01.png
#   scripts/sticker-assets/cuteness/sticker-02.png
#   ...
#   scripts/sticker-assets/mood/sticker-01.webp
#   ...

# Chạy script seed (idempotent)
make seed-stickers
# hoặc:
./scripts/seed-stickers.sh
```

Script:
1. Copy file từ `scripts/sticker-assets/<packSlug>/*` lên MinIO bucket `chat-attachments`, prefix `sticker/<packSlug>/`.
2. Insert vào Postgres `sticker_packs` + `stickers` với `ON CONFLICT DO NOTHING`.

Verify:
- MinIO console (`http://localhost:9001`, user/pass `minioadmin/minioadmin`): bucket `chat-attachments` có folder `sticker/cuteness/`.
- Postgres: `SELECT COUNT(*) FROM sticker_packs WHERE active = true;` ≥ 1.

---

## Bước 2 — Verify catalog endpoint

```bash
# Lấy token alice (login)
ALICE_TOKEN=$(curl -s -X POST http://localhost:8080/api/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"alice","password":"secret123"}' | jq -r '.token')

# List packs
curl -s -H "Authorization: Bearer $ALICE_TOKEN" \
  http://localhost:8080/api/stickers/packs | jq .

# Expected output:
# {
#   "items": [
#     {"id":"sp_xxx","slug":"cuteness","name":"Cuteness Pack",...},
#     {"id":"sp_yyy","slug":"mood","name":"Mood Pack",...}
#   ]
# }

# Detail pack
curl -s -H "Authorization: Bearer $ALICE_TOKEN" \
  http://localhost:8080/api/stickers/packs/sp_xxx | jq .

# Expected:
# {
#   "pack": {...},
#   "stickers": [{"id":"st_aaa","url":"http://localhost:9000/...","mime":"image/png","width":256,"height":256}, ...]
# }
```

---

## Bước 3 — Frontend: gửi sticker qua DM

1. `make frontend` → mở Chrome tại `http://localhost:5173` (port mặc định flutter web).
2. Login bằng `alice` (browser 1) và `bob` (browser 2 — incognito).
3. Cả 2 cùng vào DM 1-1 với người còn lại.
4. Ở alice, mở composer → click icon **Sticker** (giữa hàng action rail).
5. Bottom sheet picker mở:
   - Lần đầu mở: tab pack đầu (vd "Cuteness") active.
   - Grid sticker render 4–5 cột, mỗi sticker là asset bitmap.
6. Click 1 sticker → bottom sheet đóng + bubble sticker xuất hiện ngay phía alice.
7. Trong vòng 1.5s, bubble cũng xuất hiện ở phía bob (cùng kích thước 120×120, không khung).
8. F5 reload trang alice → mở lại DM với bob → sticker vẫn ở lịch sử đúng thứ tự.

---

## Bước 4 — Verify tab "Gần đây"

1. Sau khi gửi vài sticker (vd 3 cái khác nhau), đóng picker.
2. Mở lại picker:
   - Tab đầu hiện "Gần đây" (icon đồng hồ) active mặc định.
   - Grid hiển thị 3 sticker đã gửi gần nhất, sticker mới nhất ở đầu.
3. Click sticker thứ 2 trong "Gần đây" → gửi lại, picker đóng.
4. Mở lại picker → sticker vừa gửi lại di chuyển lên đầu tab "Gần đây".

---

## Bước 5 — Cross-cutting (smoke test với feature 003)

Trên 1 sticker đã gửi, verify:

| Action | Expected |
|---|---|
| Hover → tap reaction emoji | Reaction count tăng, badge hiện dưới sticker |
| Hover → "Trả lời" | Quote panel có placeholder "[Sticker]" (hoặc snippet phù hợp), composer focus |
| Hover → "Chuyển tiếp" → chọn user khác | Sticker xuất hiện ở DM khác đúng asset |
| Hover → "..." → "Lưu vào tin nhắn quan trọng" | Sticker xuất hiện trong màn Bookmarks |
| Hover → "..." → "Thu hồi" | Bubble đổi thành "Tin nhắn đã thu hồi"; URL asset không impacted |
| Hover → "..." → "Xoá cho tôi" | Sticker ẩn khỏi alice, vẫn còn ở bob |

---

## Bước 6 — Error path

```bash
# Gửi stickerId không tồn tại → 400 INVALID_STICKER
curl -s -X POST -H "Authorization: Bearer $ALICE_TOKEN" \
  -H 'Content-Type: application/json' \
  http://localhost:8080/api/chat/dm/<bobId>/messages \
  -d '{"stickerId":"st_fake","clientMessageId":"test-1"}' | jq .

# Expected: {"error":"INVALID_STICKER", ...}

# Gửi đồng thời text + stickerId → 400 CONFLICTING_FIELDS
curl -s -X POST -H "Authorization: Bearer $ALICE_TOKEN" \
  -H 'Content-Type: application/json' \
  http://localhost:8080/api/chat/dm/<bobId>/messages \
  -d '{"text":"hi","stickerId":"st_xxx","clientMessageId":"test-2"}' | jq .

# Expected: {"error":"CONFLICTING_FIELDS", ...}

# Disable pack trong DB → list packs không trả pack đó nữa
psql -U chat -d chat -c "UPDATE sticker_packs SET active = false WHERE slug = 'mood';"
curl -s -H "Authorization: Bearer $ALICE_TOKEN" http://localhost:8080/api/stickers/packs | jq '.items[].slug'
# Expected: chỉ còn "cuteness"

# Picker trên FE refresh → mood pack biến mất khỏi tab; tin cũ vẫn render asset
# (vì URL bubble dùng vẫn live qua MinIO public).
```

---

## Bước 7 — Performance smoke

```bash
# Đo p95 latency send sticker (cần 'hey' hoặc 'wrk' install local)
hey -n 100 -c 5 -m POST \
  -H "Authorization: Bearer $ALICE_TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{"stickerId":"st_xxx","clientMessageId":"perf-{{.RequestNum}}"}' \
  http://localhost:8080/api/chat/dm/<bobId>/messages

# Expected: p95 < 200ms (SC tương đương path text)
```

---

## Troubleshooting

| Triệu chứng | Nguyên nhân | Cách xử lý |
|---|---|---|
| Picker trống, "Không tìm thấy pack nào" | Chưa seed asset hoặc DB chưa migrate | Chạy `make seed-stickers`; kiểm tra `SELECT * FROM sticker_packs;` |
| Sticker bubble hiện icon `broken_image` | URL MinIO không reachable | Kiểm tra `docker compose ps minio`; kiểm tra `app.storage.public-base-url` |
| Reload trang, "Gần đây" mất sạch | shared_preferences bị xoá | Bình thường nếu xoá cache trình duyệt; recent là per-device |
| Send sticker → 401 | JWT hết hạn | Login lại để lấy token mới |
| Send sticker → 400 INVALID_STICKER | Pack chứa sticker đã bị admin disable | UPDATE active=true hoặc seed lại pack khác |

---

## Reference

- Spec: [spec.md](spec.md)
- Plan: [plan.md](plan.md)
- Data model: [data-model.md](data-model.md)
- API contract: [contracts/stickers-api.yaml](contracts/stickers-api.yaml)
- Roadmap (sau khi tick): [../../docs-app-chat/roadmap.md](../../docs-app-chat/roadmap.md)
