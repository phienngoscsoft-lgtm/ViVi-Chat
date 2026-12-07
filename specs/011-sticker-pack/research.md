# Phase 0 — Research: Sticker Pack

**Feature**: 011-sticker-pack | **Date**: 2026-05-18

Mọi unknown trong Technical Context của [plan.md](plan.md) được xử lý dưới đây. Format mỗi mục: **Decision** → **Rationale** → **Alternatives considered**.

---

## R1. Lưu trữ asset sticker — reuse MinIO bucket 008 hay tạo bucket riêng?

**Decision**: Reuse bucket `chat-attachments` (đã có từ 008), prefix `sticker/{packSlug}/{stickerId}.{ext}`.

**Rationale**:
- Không cần config storage credentials/endpoint mới — đã có `app.storage.*` trong [AppProperties.Storage](chat-backend/src/main/java/com/example/chat/config/AppProperties.java).
- Public URL pattern đồng nhất với 008 (`http://localhost:9000/chat-attachments/sticker/...`) — front-end chỉ cần render qua `cached_network_image` đã có.
- Sticker asset trùng nature với attachment image (PNG/WebP/GIF static + animated) — không cần cách ly bucket vì lifecycle/permission giống nhau (public read).

**Alternatives considered**:
- Bucket riêng `chat-stickers`: tăng cleanliness nhưng phải duplicate config + minio-init policy; benefit thấp.
- Lưu BLOB trong Postgres: vi phạm separation of concerns (Postgres không phải object storage), khó cache CDN sau này.

---

## R2. Seed asset sticker — admin tooling vs SQL + script?

**Decision**: Script bash `scripts/seed-stickers.sh` chạy idempotent: (a) copy file asset từ `scripts/sticker-assets/{packSlug}/*` vào MinIO qua `mc cp` (nếu có) hoặc `aws s3 cp` (S3 SDK CLI fallback); (b) execute SQL `INSERT ... ON CONFLICT (id) DO NOTHING` cho `sticker_packs` và `stickers`. Asset checked-in qua git LFS hoặc thư mục `scripts/sticker-assets/` (file CC0 hoặc tự vẽ — admin chuẩn bị riêng, không nằm trong scope code).

**Rationale**:
- Admin web UI là Out of Scope (xem spec).
- Bash script + idempotent SQL đủ cho v1, chạy 1 lần lúc deploy local.
- Đặt asset trong repo (LFS hoặc dir riêng) giúp dev nào checkout cũng có thể seed mà không cần download riêng.

**Alternatives considered**:
- Java migration class Flyway với `@MigrationCallback`: ràng buộc thêm code vào backend, khó debug nếu MinIO offline khi migrate.
- Admin REST endpoint upload: cần auth + role admin → phình scope, để feature riêng (xem Out of Scope).
- Manual SQL chạy tay: dễ quên sticker mới khi rebase / clone máy mới.

**Implementation note**: Asset file đặt tại `scripts/sticker-assets/<packSlug>/<sticker-slug>.png` (≤200KB/file). Script đọc danh sách file, hash filename → sticker id, gọi `mc cp` (preferred) hoặc fallback `curl -X PUT` qua MinIO API.

---

## R3. Recent stickers — `shared_preferences` key shape

**Decision**: Key pattern `sticker_recent_<userId>`, value là JSON string `["<stickerId1>", "<stickerId2>", ...]` (≤20 entries, prepend on send, FIFO trim).

**Rationale**:
- Scoped theo `userId` chống cross-user leak khi 2 tài khoản dùng chung trình duyệt.
- `shared_preferences` đã được dùng nhiều nơi (typing, conversation_ui, quick_reply trước đây) — nhất quán pattern.
- Không cần Hive / Drift / IndexedDB cho v1 — dataset ≤20 string.

**Alternatives considered**:
- Backend lưu recent (per-user, sync cross-device): scope creep, không phải v1 (Out of Scope).
- `flutter_secure_storage`: overkill cho dữ liệu không sensitive.
- LRU map in-memory only: mất state sau reload.

**Edge case**: Khi danh sách recent chứa sticker đã bị admin hard-delete → load API `GET /api/stickers/packs/{id}` trả không có sticker đó → client filter bỏ recent entry, persist lại. (FR-015 + FR-021).

---

## R4. Sticker realtime payload — JOIN ở server vs client lookup

**Decision**: Server JOIN `stickers` table khi serialize `MessagePayload` (cả realtime publish và history endpoint), trả về `stickerRef` chứa đầy đủ `{id, url, mime, width, height}` cho mỗi tin có `stickerId != null`.

**Rationale**:
- Client KHÔNG cần round-trip thêm để render mỗi tin — UX mượt.
- Bảng `stickers` nhỏ (≤100 row), JOIN cost không đáng kể.
- Nếu admin update URL sau → tin cũ vẫn render URL mới (FR-006 — "lưu reference, không copy URL"). Đúng intent.

**Alternatives considered**:
- Trả chỉ `stickerId` → client gọi `/api/stickers/by-id/{stickerId}` lazy: phải thêm endpoint mới + N+1 risk khi load lịch sử có nhiều sticker.
- Snapshot copy URL/width/height vào `messages` table: bloat schema, FR-006 đã chốt là live reference.

---

## R5. Validate `stickerId` ở backend khi send

**Decision**: `DmService.send()` khi nhận `stickerId != null`:
1. Validate exclusive: `text` null/blank + `attachment` null + `stickerId` not blank → contentType = sticker. Nếu nhiều field non-null → 400 `EMPTY_MESSAGE` hoặc `CONFLICTING_FIELDS` (chọn 1 code mới cho rõ).
2. Load sticker từ `StickerRepository.findById(stickerId)` → nếu không tìm thấy hoặc `pack.active = false` → 400 `INVALID_STICKER`.
3. Persist message với `sticker_id = stickerId`, content_type = "sticker", các cột attachment_* null.
4. Serialize payload trả về kèm `stickerRef` (load qua JOIN ở `toPayload`).

**Rationale**:
- Defense in depth: client chỉ gửi ID, server tự verify tồn tại + active để chống injection.
- Pack disable → cấm gửi sticker thuộc pack đó (theo Q3 clarify), nhưng tin cũ vẫn render (chỉ ảnh hưởng send mới).
- Tách code mới `INVALID_STICKER` cho rõ ràng error envelope.

**Alternatives considered**:
- Trust client hoàn toàn (FR-006 đã nói lưu ID): vẫn phải verify foreign key để giữ integrity.
- Soft validation (cho phép gửi sticker từ pack disable): conflicting với clarify Q3 — không.

---

## R6. Schema migration — gộp hay tách?

**Decision**: 1 file `V12__sticker_packs_and_messages_sticker_ref.sql` chứa:
- CREATE TABLE `sticker_packs`
- CREATE TABLE `stickers` (FK pack_id REFERENCES sticker_packs)
- ALTER TABLE `messages` ADD COLUMN `sticker_id VARCHAR(64)` (nullable, không FK cứng để không block delete sticker — soft reference, app-level)
- CREATE INDEX `idx_stickers_pack_sort` ON stickers(pack_id, sort_order)
- CREATE INDEX `idx_sticker_packs_active_sort` ON sticker_packs(active, sort_order) WHERE active = true

**Rationale**:
- Cùng feature, dễ rollback (revert 1 file). Plan list không đổi nhanh.
- `messages.sticker_id` không có FK hard tới `stickers.id` để cho phép admin hard-delete sticker mà không break tin cũ (FR-015 fallback). Trade-off: integrity dựa app-level + UI fallback.

**Alternatives considered**:
- 2 file (V12 + V13): plan từng gợi ý, nhưng splitting không add value cho feature đơn lẻ.
- FK hard với `ON DELETE SET NULL`: cleaner nhưng admin xoá sticker → tin cũ thành "sticker rỗng" → message orphaned. Logic phức tạp hơn vs soft FK.

---

## R7. UI bottom sheet picker — tab order + first-open behavior

**Decision**: Tab thứ tự (trái → phải): "Gần đây" (chỉ hiện nếu non-empty) → pack 1 → pack 2 → … Tab active mặc định khi mở picker:
- Có "Gần đây" non-empty → active "Gần đây".
- Không có "Gần đây" → active pack đầu tiên (sort_order min).

**Rationale**:
- Zalo/Telegram đều dùng pattern này — user expectation.
- Tab "Gần đây" được "ưu tiên" để repeat-send sticker nhanh hơn (mục đích chính của recent).
- Ẩn tab "Gần đây" nếu rỗng giúp picker đỡ rườm rà cho user mới (lần đầu mở chưa từng gửi sticker).

**Alternatives considered**:
- Tab "Gần đây" cuối cùng: counter-intuitive cho user Zalo-quen.
- Luôn show tab "Gần đây" kể cả rỗng: chiếm chỗ, tăng cognitive load lần đầu.
- Mặc định pack 1 luôn active: bỏ qua UX boost của recent.

---

## R8. Animated GIF — Flutter Web rendering

**Decision**: Dùng `cached_network_image` (đã có ở 008). Flutter `Image.network` chạy GIF auto-play trên CanvasKit web renderer. Không cần dep mới.

**Rationale**:
- Đã verify trên 008 (image rendering pipeline).
- `cached_network_image` có cache + placeholder/error widget — đỡ flash trắng khi load.

**Alternatives considered**:
- `extended_image`: nhiều feature hơn nhưng add dep mới, không justified.
- WebP animated: support tốt trên Flutter Web nhưng không phổ biến CC0 asset bằng GIF.

---

## R9. Endpoint catalog auth requirement

**Decision**: 2 endpoint `GET /api/stickers/packs` và `GET /api/stickers/packs/{packId}` require JWT app token (đi qua `AuthFilter` đã có), không có public access.

**Rationale**:
- Đồng nhất với mọi endpoint `/api/**` khác (trừ `/api/auth/*`).
- Catalog không phải secret nhưng cần biết requester để pre-load hợp lý sau này (vd whitelist pack premium per-user).

**Alternatives considered**:
- Public không auth: dễ probe & abuse (vd scrape sticker URLs cho re-host) — không cần thiết v1.

---

## R10. Test strategy — boundary cho sticker

**Decision**:
- Backend unit `StickerServiceTest`: in-memory list (mock `StickerRepository` qua Mockito) — không cần Postgres.
- Backend IT `StickerControllerIT` (Testcontainers Postgres): test full path 2 endpoint + filter `active = true` + sticker JOIN khi history (qua DM endpoint).
- Backend IT `DmServiceStickerIT` (Testcontainers Postgres): send sticker thành công + validate `INVALID_STICKER` + `CONFLICTING_FIELDS` + pack disable không gửi được.
- Frontend widget test `MessageBubbleSticker`: render với attachment-like ref + aspect ratio handling (square / portrait / landscape).
- Frontend unit `RecentStickerRepository`: shared_prefs mock — load empty / prepend / trim ≤20 / filter sticker đã bị xoá.
- Frontend widget `StickerPickerSheet`: render với 2 pack mock + tap chèn callback.

**Rationale**: Theo CLAUDE.md, mỗi endpoint mới ≥1 unit + ≥1 IT cho happy + error path. Widget test cho UI mới.

**Alternatives considered**:
- Skip widget test cho picker sheet: vi phạm DoD CLAUDE.md.
- E2E browser test (Playwright/Cypress): out of scope hiện tại (project không có infra này).
