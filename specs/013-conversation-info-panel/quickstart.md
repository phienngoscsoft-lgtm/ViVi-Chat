# Quickstart — Feature 013 Conversation Info Panel

**Date**: 2026-05-19 | **Branch**: `013-conversation-info-panel`

Hướng dẫn chạy local + smoke test thủ công sau khi implement feature 013.

---

## 1. Prerequisites

- Đã setup môi trường theo [docs-app-chat/setup.md](../../docs-app-chat/setup.md).
- Docker compose chạy: `make up` (Centrifugo + Postgres).
- `.env` đã có các biến `POSTGRES_*`, `APP_JWT_SECRET`, `CENTRIFUGO_*`.

---

## 2. Chạy backend

```bash
cd chat-backend
./mvnw spring-boot:run
```

Flyway sẽ tự apply V14 và V15. Xác nhận log:

```
o.f.c.i.s.JdbcTableSchemaHistory  : Schema "public" has 13 migrations
Migrating schema "public" to version "14 - conversation member pin mute"
Migrating schema "public" to version "15 - messages has url"
```

Kiểm tra schema:

```bash
docker compose -f docker-compose.dev.yml exec postgres \
  psql -U postgres -d chat -c "\d conversation_members"
docker compose -f docker-compose.dev.yml exec postgres \
  psql -U postgres -d chat -c "\d messages"
```

Cột `pinned_at`, `muted_until`, `has_url`, `first_url` phải có.

---

## 3. Chạy frontend

```bash
cd chat_frontend
flutter pub get
flutter run -d chrome --web-port=5000
```

Trình duyệt mở `http://localhost:5000`. Đăng nhập 2 tài khoản test (vd `alice` / `bob`) ở 2 cửa sổ riêng để smoke test pin/mute per-user.

---

## 4. Smoke test các user story

### US1 — Mở panel & pin/mute (P1)

1. Alice mở DM với Bob.
2. Bấm icon "i" trên AppBar → panel mở.
   - Màn rộng (≥1024px): panel hiển thị bên phải, ChatScreen co lại.
   - Màn hẹp (<1024px): push route fullscreen `/chat/:id/info`.
3. Verify Header: avatar Bob, tên hiển thị, @bob, icon bút chì disabled (tap → toast "Sắp ra mắt").
4. Verify 3 nút action tròn: chuông, ghim, người + dấu cộng.
5. Tap "Ghim hội thoại" → icon active. Quay về danh sách → conversation Bob ở trên cùng với icon pin nhỏ.
6. Tap "Ghim hội thoại" lần nữa → bỏ ghim. Quay về danh sách → conversation về vị trí cũ.
7. Tap "Tắt thông báo" → bottom sheet hiện 4 lựa chọn.
8. Chọn "1 giờ" → sheet đóng. Quay về danh sách → icon mute (chuông gạch) hiện, badge unread grey-out.
9. Mở lại sheet → thấy thêm option "Bỏ tắt thông báo" ở cuối. Tap → mute xoá.
10. Tap "Tạo nhóm trò chuyện" → toast "Sắp ra mắt" (debounced).
11. Tap lại icon "i" (panel đang mở) → panel đóng (web wide). Trên mobile thì nút back.

**Cross-user verify (per-user)**: Bob đăng nhập, mở danh sách → conversation Alice KHÔNG bị pin. Hai user độc lập (FR-035, SC-007).

### US2 — Media gallery (P2)

1. Alice gửi 3 ảnh + 2 video cho Bob.
2. Bob mở panel info → section "Ảnh/Video" hiện 5 thumbnail mới nhất (lưới 4×2, các ô trống grey).
3. Video có icon play overlay góc dưới-phải.
4. Tap collapse header section → section thu lại, mũi tên chuyển hướng.
5. Alice gửi thêm 4 ảnh nữa (tổng > 8) → Bob refresh panel → section hiện đủ 8 thumbnail, nút "Xem tất cả" enable.
6. Tap "Xem tất cả" → screen fullscreen grid paginated, scroll xuống load thêm.
7. Tap một thumbnail → mở image viewer (đã có sẵn).

**Empty state**: tạo conversation mới chưa gửi gì → section hiện text "Chưa có Ảnh/Video được chia sẻ trong hội thoại này", không có lưới.

### US3 — File (P3)

1. Alice gửi 6 file (PDF, DOCX, ZIP, JPG-as-file…).
2. Bob mở panel → section "File" hiện 5 file mới nhất với icon mime, tên, size, ngày.
3. Tap "Xem tất cả" → screen list paginated.
4. Tap một item → trigger handler tải/mở (Browser download / mở tab mới).

### US4 — Link (P3)

1. Alice gửi 4 tin TEXT:
   - `"Xem cái này: https://github.com/anthropics/claude-code"`
   - `"Có link luôn https://flutter.dev và https://dart.dev hai cái"`
   - `"Tin không có link"`
   - `"www.example.com"` (không có scheme — không bắt)
2. Bob mở panel → section "Link" hiện 2 link (tin 1 và tin 2, mỗi tin 1 dòng). Tin 2 hiển thị URL đầu tiên = `https://flutter.dev`.
3. Verify domain rút đúng (`github.com`, `flutter.dev`).
4. Tap link → mở browser/tab mới.
5. Tin "Tin không có link" và "www.example.com" KHÔNG xuất hiện ở section.

**Edge — Link kèm media**: Alice gửi 1 ảnh có caption `"Đẹp quá https://unsplash.com"`. → Tin này phải xuất hiện ở **cả** Media section **và** Link section (FR-026, AC8 của US4).

---

## 5. Backend integration test

```bash
cd chat-backend
./mvnw test -Dtest=ConversationInfoControllerIT,ConversationMediaControllerIT,ConversationPreferencesControllerIT,UrlExtractorTest
```

Tất cả phải xanh. Mỗi controller test có `@Nested` theo nhóm (happy, 403, 404, validation).

---

## 6. Frontend widget test

```bash
cd chat_frontend
flutter test test/features/chat/info/
```

3 file test (`info_section_test.dart`, `media_grid_test.dart`, `conversation_info_state_test.dart`) phải xanh.

---

## 7. Kiểm tra Definition of Done

- [ ] `./mvnw verify` xanh — backend.
- [ ] `flutter test` xanh — frontend.
- [ ] [docs-app-chat/api.md](../../docs-app-chat/api.md) đã có 6 endpoint mới.
- [ ] [docs-app-chat/roadmap.md](../../docs-app-chat/roadmap.md) đánh dấu 013 done, ghi rõ scope đã ship.
- [ ] Test thủ công US1-US4 ở mục 4 đã pass.
- [ ] Không commit `.env` / secret.
- [ ] Không log payload mute/pin (verify bằng grep `log.info.*pin\|mute` trong service).

---

## 8. Rollback nhanh nếu cần

```bash
# Rollback Flyway (nếu thật sự cần — Flyway không tự undo, cần thực thi tay):
docker compose exec postgres psql -U postgres -d chat <<'EOF'
DROP INDEX IF EXISTS idx_messages_conv_has_url_created;
ALTER TABLE messages DROP COLUMN IF EXISTS first_url;
ALTER TABLE messages DROP COLUMN IF EXISTS has_url;
DROP INDEX IF EXISTS idx_conv_members_user_pinned;
ALTER TABLE conversation_members DROP COLUMN IF EXISTS muted_until;
ALTER TABLE conversation_members DROP COLUMN IF EXISTS pinned_at;
DELETE FROM flyway_schema_history WHERE version IN ('14','15');
EOF
```

(Chỉ dùng ở local — production phải tạo migration revert mới.)
