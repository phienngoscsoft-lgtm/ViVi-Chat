---
description: "Task list — Sticker Pack feature 011"
---

# Tasks: Sticker Pack

**Input**: Design documents from `/specs/011-sticker-pack/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/stickers-api.yaml](contracts/stickers-api.yaml)

**Tests**: BẮT BUỘC theo CLAUDE.md DoD — mỗi endpoint mới ≥1 unit + ≥1 IT; widget mới ≥1 widget test; notifier/repository Riverpod ≥1 unit test. `@DisplayName` tiếng Việt + `@Nested` cho backend.

**Organization**: Tasks gom theo user story để có thể implement + test độc lập từng increment.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Parallel-safe (file khác nhau, không phụ thuộc task chưa xong)
- **[Story]**: User story label (US1/US2/US3). Setup/Foundational/Polish KHÔNG label.
- Mỗi task có đường dẫn file cụ thể.

## Path Conventions

- Backend: `chat-backend/src/main/java/com/example/chat/...`, test ở `chat-backend/src/test/java/com/example/chat/...`
- Frontend: `chat_frontend/lib/...`, test ở `chat_frontend/test/...`
- Scripts: `scripts/`
- Docs: `docs-app-chat/`

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Khởi tạo cấu trúc thư mục feature. Không cần thêm dep mới (reuse 008 cho cached_network_image, shared_preferences đã có cho recent storage).

- [X] T001 Tạo package backend [chat-backend/src/main/java/com/example/chat/chat/sticker/](chat-backend/src/main/java/com/example/chat/chat/sticker/) (mkdir, sẽ chứa Controller/Service/Repository/Entity/Dtos)
- [X] T002 [P] Tạo thư mục frontend [chat_frontend/lib/features/chat/sticker/](chat_frontend/lib/features/chat/sticker/) (mkdir, chứa picker_sheet + state)
- [X] T003 [P] Tạo thư mục seed asset [scripts/sticker-assets/cuteness/](scripts/sticker-assets/cuteness/) và [scripts/sticker-assets/mood/](scripts/sticker-assets/mood/) (sẽ chứa file PNG/WebP do admin chuẩn bị — tạm để placeholder `.gitkeep`)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Migration DB + entity layer + content-type constant + seed pipeline. PHẢI hoàn tất trước US1.

**⚠️ CRITICAL**: Không user story nào start được trước khi phase này xong.

- [X] T004 Tạo Flyway migration [chat-backend/src/main/resources/db/migration/V12__sticker_packs_and_messages_sticker_ref.sql](chat-backend/src/main/resources/db/migration/V12__sticker_packs_and_messages_sticker_ref.sql) — sao SQL từ data-model.md (CREATE TABLE sticker_packs + stickers + ADD COLUMN messages.sticker_id + 2 index)
- [X] T005 Mở rộng [chat-backend/src/main/java/com/example/chat/chat/message/MessageContentType.java](chat-backend/src/main/java/com/example/chat/chat/message/MessageContentType.java) thêm constant `STICKER = "sticker"`
- [X] T006 Mở rộng [chat-backend/src/main/java/com/example/chat/chat/message/MessageEntity.java](chat-backend/src/main/java/com/example/chat/chat/message/MessageEntity.java) thêm field `stickerId` (`@Column(name="sticker_id")` nullable) + getter/setter
- [X] T007 [P] Tạo entity [chat-backend/src/main/java/com/example/chat/chat/sticker/StickerPackEntity.java](chat-backend/src/main/java/com/example/chat/chat/sticker/StickerPackEntity.java) — JPA `@Entity @Table(name="sticker_packs")` mapping đầy đủ 8 column
- [X] T008 [P] Tạo entity [chat-backend/src/main/java/com/example/chat/chat/sticker/StickerEntity.java](chat-backend/src/main/java/com/example/chat/chat/sticker/StickerEntity.java) — JPA `@Entity @Table(name="stickers")` mapping 8 column + `@ManyToOne` tới StickerPackEntity (FetchType.LAZY)
- [X] T009 [P] Tạo [chat-backend/src/main/java/com/example/chat/chat/sticker/StickerPackRepository.java](chat-backend/src/main/java/com/example/chat/chat/sticker/StickerPackRepository.java) extends JpaRepository<StickerPackEntity, String>, method `findByActiveTrueOrderBySortOrderAsc()` + `findByIdAndActiveTrue(String id)` + `findBySlugAndActiveTrue(String slug)`
- [X] T010 [P] Tạo [chat-backend/src/main/java/com/example/chat/chat/sticker/StickerRepository.java](chat-backend/src/main/java/com/example/chat/chat/sticker/StickerRepository.java) extends JpaRepository<StickerEntity, String>, method `findByPackIdOrderBySortOrderAsc(String packId)` + `findById(String id)` + `countByPackId(String packId)`
- [X] T011 Tạo script seed [scripts/seed-stickers.sh](scripts/seed-stickers.sh) — bash idempotent: (a) `mc cp` file từ `scripts/sticker-assets/<slug>/*` lên MinIO bucket `chat-attachments` prefix `sticker/<slug>/`; (b) generate SQL `INSERT INTO sticker_packs ... ON CONFLICT (id) DO NOTHING` + tương tự cho stickers; (c) exit code phản ánh kết quả
- [X] T012 [P] Thêm target `make seed-stickers` vào [Makefile](Makefile) gọi script ở T011 với hướng dẫn ngắn (echo "đảm bảo make up đã chạy")

**Checkpoint**: Foundation ready — backend có entity/repo, migration sẵn sàng apply lúc Spring Boot khởi động; admin có thể seed 1 lần. User story implementation có thể bắt đầu.

---

## Phase 3: User Story 1 — Gửi sticker từ pack mặc định (Priority: P1) 🎯 MVP

**Goal**: End-to-end MVP — user mở picker (1 pack), tap sticker → gửi vào DM, peer nhận realtime, render bubble 120×120 no-frame. Bao phủ FR-001 đến FR-008, FR-014, FR-017, FR-018.

**Independent Test**: 
- A và B trong DM 1-1. A tap icon sticker trong composer → bottom sheet mở hiển thị pack mặc định "cuteness" với ≥8 sticker.
- A tap sticker thứ 3 → sheet đóng, bubble sticker hiện ở phía A trong vòng 300ms.
- B (browser khác) thấy bubble sticker trong vòng 1.5s.
- Reload trang A → mở lại DM → sticker còn ở lịch sử, render đúng aspect ratio cap cạnh dài 120.

### Backend tests (write before implementation)

- [X] T013 [P] [US1] Test [chat-backend/src/test/java/com/example/chat/chat/sticker/StickerServiceTest.java](chat-backend/src/test/java/com/example/chat/chat/sticker/StickerServiceTest.java) — unit, mock repository, cover: list packs active only, get pack detail with stickers, get pack 404 khi inactive, get sticker by id 404 khi inactive/missing
- [X] T014 [P] [US1] Test [chat-backend/src/test/java/com/example/chat/chat/sticker/StickerControllerIT.java](chat-backend/src/test/java/com/example/chat/chat/sticker/StickerControllerIT.java) — integration (Testcontainers Postgres) + `@Nested` 2 nhóm: "GET /api/stickers/packs" (200 active only + 401 thiếu JWT) và "GET /api/stickers/packs/{id}" (200 with stickers + 404 inactive + 401 thiếu JWT)
- [X] T015 [P] [US1] Test [chat-backend/src/test/java/com/example/chat/chat/dm/DmServiceStickerIT.java](chat-backend/src/test/java/com/example/chat/chat/dm/DmServiceStickerIT.java) — integration cover send sticker happy + `INVALID_STICKER` (id không tồn tại) + `INVALID_STICKER` (pack inactive) + `CONFLICTING_FIELDS` (text + stickerId cùng có) + idempotency clientMessageId

### Backend implementation

- [X] T016 [P] [US1] Tạo [chat-backend/src/main/java/com/example/chat/chat/sticker/StickerDtos.java](chat-backend/src/main/java/com/example/chat/chat/sticker/StickerDtos.java) — 3 record: `StickerPackSummary(id, slug, name, coverUrl, stickerCount, sortOrder, version)`, `StickerRef(id, url, mime, width, height)`, `PackDetailResponse(StickerPackSummary pack, List<StickerRef> stickers)`, `PackListResponse(List<StickerPackSummary> items)`
- [X] T017 [US1] Tạo [chat-backend/src/main/java/com/example/chat/chat/sticker/StickerService.java](chat-backend/src/main/java/com/example/chat/chat/sticker/StickerService.java) — `@Service`, constructor inject 2 repository, method: `listActivePacks()` → `PackListResponse`, `getPackDetail(String packIdOrSlug)` → `PackDetailResponse` (throw `ApiException.notFound` nếu inactive), `findStickerForSend(String id)` → `StickerEntity` (throw `INVALID_STICKER` nếu inactive/missing); chỉ trả pack/sticker active
- [X] T018 [US1] Tạo [chat-backend/src/main/java/com/example/chat/chat/sticker/StickerController.java](chat-backend/src/main/java/com/example/chat/chat/sticker/StickerController.java) — `@RestController @RequestMapping("/api/stickers")`, 2 endpoint `GET /packs` và `GET /packs/{packId}`; trả DTO; auth qua `AuthFilter` (đã chung)
- [X] T019 [US1] Mở rộng [chat-backend/src/main/java/com/example/chat/chat/dm/DmDtos.java](chat-backend/src/main/java/com/example/chat/chat/dm/DmDtos.java): `SendMessageRequest` thêm field optional `stickerId`; `MessagePayload` thêm field optional `sticker` (kiểu `StickerDtos.StickerRef`); cập nhật `.of()` factory signature
- [X] T020 [US1] Mở rộng [chat-backend/src/main/java/com/example/chat/chat/dm/DmService.java](chat-backend/src/main/java/com/example/chat/chat/dm/DmService.java): inject `StickerService` + `StickerRepository`; trong `persistDmMessage` thêm validate exclusive (text/attachment/stickerId — đúng 1 nhóm); nếu stickerId non-blank gọi `findStickerForSend` (throws INVALID_STICKER); persist `sticker_id` vào entity, derive `contentType = STICKER`. Thêm helper `buildStickerRef(MessageEntity m)` JOIN qua repo khi serialize `toPayload`. Throw `CONFLICTING_FIELDS` (mới) khi ≥2 nhóm field non-null
- [X] T021 [US1] Mở rộng callers của `MessagePayload.of()` ([BookmarkService.java](chat-backend/src/main/java/com/example/chat/chat/bookmark/BookmarkService.java), [PinService.java](chat-backend/src/main/java/com/example/chat/chat/pin/PinService.java), [ForwardService.java](chat-backend/src/main/java/com/example/chat/chat/forward/ForwardService.java)) để truyền `stickerRef` (build qua helper hoặc reuse pattern)
- [X] T022 [US1] Mở rộng [chat-backend/src/main/java/com/example/chat/chat/forward/ForwardService.java](chat-backend/src/main/java/com/example/chat/chat/forward/ForwardService.java) — khi forward tin có sticker_id, copy sticker_id sang message mới (tương tự cách 008 forward attachment)

### Frontend tests (write before implementation)

- [X] T023 [P] [US1] Test [chat_frontend/test/data/models/sticker_test.dart](chat_frontend/test/data/models/sticker_test.dart) — parse `Sticker.fromJson` happy + roundtrip toJson; aspect ratio helper (square / portrait / landscape)
- [X] T024 [P] [US1] Test [chat_frontend/test/features/chat/widgets/message_bubble_sticker_test.dart](chat_frontend/test/features/chat/widgets/message_bubble_sticker_test.dart) — render với sticker square (120×120), portrait (96×120), landscape (120×60); render fallback khi sticker null (placeholder "Sticker không khả dụng"); render khi `isRecalled=true` chuyển placeholder

### Frontend implementation

- [X] T025 [P] [US1] Tạo [chat_frontend/lib/data/models/sticker.dart](chat_frontend/lib/data/models/sticker.dart) — class `Sticker` (id, url, mime, width, height) + factory `fromJson` + `toJson` + getter `aspectRatio` (cap cạnh dài tại 120 tính `renderWidth/renderHeight`)
- [X] T026 [P] [US1] Tạo [chat_frontend/lib/data/models/sticker_pack.dart](chat_frontend/lib/data/models/sticker_pack.dart) — class `StickerPack` (id, slug, name, coverUrl, stickerCount, sortOrder, version) + `fromJson`
- [X] T027 [US1] Tạo [chat_frontend/lib/data/sticker_repository.dart](chat_frontend/lib/data/sticker_repository.dart) — class `StickerRepository` qua `ApiClient`: `listPacks()` → `Future<List<StickerPack>>`, `getPack(String idOrSlug)` → `Future<(StickerPack, List<Sticker>)>`; cache list packs trong field private cho session; provider `stickerRepositoryProvider`
- [X] T028 [US1] Mở rộng [chat_frontend/lib/data/models/message.dart](chat_frontend/lib/data/models/message.dart) — thêm field `Sticker? sticker` vào `ChatMessage`; `fromJson` parse `sticker`; `copyWith` preserve
- [X] T029 [US1] Mở rộng [chat_frontend/lib/data/chat_repository.dart](chat_frontend/lib/data/chat_repository.dart) — `sendDm` thêm `String? stickerId` named param, body include `if (stickerId != null) 'stickerId': stickerId`
- [X] T030 [P] [US1] Tạo widget [chat_frontend/lib/features/chat/widgets/message_bubble_sticker.dart](chat_frontend/lib/features/chat/widgets/message_bubble_sticker.dart) — render `CachedNetworkImage` với `width/height` tính theo `Sticker.aspectRatio` (cap 120 logical pixel), không bubble background; placeholder spinner; errorWidget icon "Sticker không khả dụng"
- [X] T031 [US1] Mở rộng [chat_frontend/lib/features/chat/widgets/message_bubble.dart](chat_frontend/lib/features/chat/widgets/message_bubble.dart) — thêm prop `Sticker? sticker`; trong logic `noBubble` thêm điều kiện `contentType == 'sticker'`; nhánh render mới `else if (hasSticker && contentType == 'sticker') MessageBubbleSticker(...)`
- [X] T032 [US1] Mở rộng [chat_frontend/lib/services/centrifugo_service.dart](chat_frontend/lib/services/centrifugo_service.dart) — parse field `sticker` trong realtime payload `data.message` thành `Sticker` (giống cách parse `attachment` của 008)
- [X] T033 [US1] Tạo widget basic [chat_frontend/lib/features/chat/sticker/sticker_picker_sheet.dart](chat_frontend/lib/features/chat/sticker/sticker_picker_sheet.dart) — BottomSheet hiển thị 1 pack mặc định (chưa tab — sẽ thêm ở US2); grid 4 cột, tap sticker → callback `onPick(sticker)`; loading/error state có "Thử lại" button
- [X] T034 [US1] Mở rộng [chat_frontend/lib/features/chat/widgets/message_composer.dart](chat_frontend/lib/features/chat/widgets/message_composer.dart) — thêm prop `VoidCallback? onPickSticker`; trong action rail wire icon `Icons.sticky_note_2_outlined` (đang stub) gọi callback nếu non-null, fallback `_showComingSoon("Sticker")` nếu null
- [X] T035 [US1] Mở rộng [chat_frontend/lib/features/chat/chat_screen.dart](chat_frontend/lib/features/chat/chat_screen.dart) — import `StickerPickerSheet`, thêm method `_pickAndSendSticker()`: show bottom sheet, on pick gọi `chatRepository.sendDm(peerId, '', stickerId: s.id)`; pass `onPickSticker: _pickAndSendSticker` vào `_buildComposer()`; trong list builder pass `sticker: m.sticker` vào `MessageBubble`

**Checkpoint**: US1 hoàn tất → tin sticker gửi/nhận end-to-end. Test backend xanh + flutter test xanh + manual smoke (alice gửi → bob thấy realtime + reload).

---

## Phase 4: User Story 2 — Duyệt nhiều pack (Priority: P2)

**Goal**: Picker hiển thị tab giữa các pack (vd "cuteness" và "mood"); user chuyển tab → grid đổi sticker. FR-002, FR-004 (lazy load + cache).

**Independent Test**: Seed 2 pack. Mở picker → thấy tab bar 2 pack, pack đầu active. Tap tab pack 2 → grid render đúng sticker pack 2 trong dưới 300ms. Gửi sticker từ pack 2 thành công.

### Tests

- [X] T036 [P] [US2] Test [chat_frontend/test/features/chat/sticker/sticker_picker_sheet_test.dart](chat_frontend/test/features/chat/sticker/sticker_picker_sheet_test.dart) — render với 2 mock pack, verify tab bar có đúng 2 tab; tap tab 2 → grid sticker đổi; tap sticker → callback fire với đúng sticker.id

### Implementation

- [X] T037 [US2] Mở rộng [chat_frontend/lib/features/chat/sticker/sticker_picker_sheet.dart](chat_frontend/lib/features/chat/sticker/sticker_picker_sheet.dart) — wrap content trong `DefaultTabController`/`TabBar` + `TabBarView`; tab hiển thị `coverUrl` (hoặc text fallback) của pack; lazy load sticker cho tab khi user tap (gọi `getPack(id)` khi chưa có cache trong-state)
- [X] T038 [US2] Cache pack list + pack detail trong [chat_frontend/lib/data/sticker_repository.dart](chat_frontend/lib/data/sticker_repository.dart) qua Map<String, List<Sticker>> in-memory (per provider instance); invalidate khi user logout (provider scope theo session)

**Checkpoint**: US2 hoàn tất → picker hỗ trợ multi-pack với tab navigation + cache.

---

## Phase 5: User Story 3 — Tab "Gần đây" (Priority: P3)

**Goal**: Tab "Gần đây" đầu thanh tab hiển thị sticker đã gửi gần nhất (≤20), filter sticker đã bị admin xoá. FR-012, FR-013.

**Independent Test**: User chưa gửi sticker → tab "Gần đây" ẩn. Gửi 3 sticker → mở lại picker thấy tab "Gần đây" có 3 entry, sticker mới nhất ở đầu. Gửi 25 sticker → "Gần đây" giữ 20 entry mới nhất. Admin xoá sticker trong recent → load lại picker ẩn entry đó.

### Tests

- [X] T039 [P] [US3] Test [chat_frontend/test/features/chat/sticker/recent_sticker_repository_test.dart](chat_frontend/test/features/chat/sticker/recent_sticker_repository_test.dart) — `SharedPreferences.setMockInitialValues({})`; cover: load empty initial; `recordSend` prepend + dedupe; trim khi vượt 20; `filterAlive` loại entry không có trong aliveIds; multi-user scope (key khác nhau theo userId)

### Implementation

- [X] T040 [P] [US3] Tạo [chat_frontend/lib/features/chat/sticker/state/recent_sticker_repository.dart](chat_frontend/lib/features/chat/sticker/state/recent_sticker_repository.dart) — class `RecentStickerRepository`, method `load(String userId) → Future<List<String>>`, `recordSend(String userId, String stickerId)` prepend+dedupe+trim20+save, `filterAlive(String userId, Set<String> aliveIds)`. Key format `sticker_recent_<userId>`. JSON-encode list to string. Provider `recentStickerRepositoryProvider`
- [X] T041 [US3] Mở rộng [chat_frontend/lib/features/chat/sticker/sticker_picker_sheet.dart](chat_frontend/lib/features/chat/sticker/sticker_picker_sheet.dart) — đầu danh sách tab thêm "Gần đây" (icon `Icons.access_time`) chỉ khi list non-empty; render grid sticker map từ id qua aliveStickers; tap chèn như tab thường
- [X] T042 [US3] Mở rộng [chat_frontend/lib/features/chat/chat_screen.dart](chat_frontend/lib/features/chat/chat_screen.dart) `_pickAndSendSticker` — sau khi `sendDm` thành công gọi `recentRepo.recordSend(currentUserId, sticker.id)`; trước khi mở picker gọi `recentRepo.load(userId)` để biết tab "Gần đây" có cần hiện

**Checkpoint**: US3 hoàn tất → recent sticker được track per-user, render tab đầu picker, filter sticker đã chết.

---

## Phase 6: Polish & Cross-Cutting

**Purpose**: Documentation update, regression smoke, performance baseline.

- [X] T043 [P] Cập nhật [docs-app-chat/api.md](docs-app-chat/api.md) — thêm section "Stickers" với 2 endpoint catalog + mô tả mở rộng `POST /messages` (stickerId field)
- [X] T044 [P] Cập nhật [docs-app-chat/data-model.md](docs-app-chat/data-model.md) — thêm schema `sticker_packs`, `stickers`, cột `messages.sticker_id`
- [X] T045 [P] Cập nhật [docs-app-chat/centrifugo-integration.md](docs-app-chat/centrifugo-integration.md) — thêm shape `sticker` trong realtime payload `chat:dm:*`
- [X] T046 [P] Tick [docs-app-chat/roadmap.md](docs-app-chat/roadmap.md) — mục Giai đoạn 2 hoặc 4, đánh dấu 011 done với tóm tắt 2-3 dòng
- [ ] T047 Chạy [quickstart.md](specs/011-sticker-pack/quickstart.md) end-to-end manual với seed asset thật (≥4 sticker, 2 pack): verify 6 bước + cross-cutting smoke (reply/forward/react/bookmark/recall/hide-for-me trên sticker bằng tay theo bảng Step 5)
- [ ] T048 Performance smoke: `hey -n 100 -c 5` cho `POST /api/chat/dm/{peerId}/messages` với stickerId, ghi p95 trong [research.md](research.md) hoặc một file `perf-notes.md` (mục tiêu < 200ms p95)
- [X] T049 Chạy `mvn verify` (backend) + `flutter analyze` + `flutter test` tất cả xanh; fix bất kỳ test nào fail sau merge change phase 2-5

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: Không phụ thuộc — chạy ngay.
- **Foundational (Phase 2)**: Sau Setup. **BLOCKS mọi user story**. T004 (migration) → T005-T010 entity/repo. T011 (seed script) độc lập nhưng cần T004 để có schema.
- **US1 (Phase 3)**: Sau Foundational. Backend (T013-T022) và Frontend (T023-T035) có thể song song giữa 2 team. Trong cùng side: tests trước impl.
- **US2 (Phase 4)**: Sau US1 (vì cần `StickerPickerSheet` đã có). Nhỏ — chỉ thêm tab.
- **US3 (Phase 5)**: Sau US1. Có thể song song US2 (touch khác file: T040 recent repo).
- **Polish (Phase 6)**: Sau khi tất cả US đã merge.

### User Story Dependencies

- **US1 (P1)**: MVP — không phụ thuộc story khác.
- **US2 (P2)**: Tái dùng `StickerPickerSheet` của US1 (mở rộng, không rewrite). Có thể chạy độc lập US3.
- **US3 (P3)**: Tái dùng `StickerPickerSheet` của US1. Touch khác file với US2 → có thể parallel.

### Within Each User Story

- Tests viết trước implementation (TDD theo CLAUDE.md DoD).
- Backend: entity/repo → service → controller → DM integration.
- Frontend: model → repository → widget → screen wiring.

### Parallel Opportunities

- T002, T003: setup paths khác nhau → parallel.
- T007, T008, T009, T010: 4 file độc lập (2 entity + 2 repo) → parallel.
- T013, T014, T015: 3 test class khác nhau, file riêng → parallel.
- T016, T023, T024, T025, T026: DTO + 4 frontend test/model độc lập → parallel.
- T030: widget bubble (độc lập với composer) → parallel với T033 (picker).
- T036, T039: test US2 và US3 file riêng → parallel.
- T043, T044, T045, T046: 4 doc file riêng → parallel.

---

## Parallel Example: Foundational Phase

```bash
# Sau khi T004 (migration) xong, launch 4 parallel:
Task: "T007 Tạo StickerPackEntity.java trong chat-backend/.../sticker/"
Task: "T008 Tạo StickerEntity.java trong chat-backend/.../sticker/"
Task: "T009 Tạo StickerPackRepository.java trong chat-backend/.../sticker/"
Task: "T010 Tạo StickerRepository.java trong chat-backend/.../sticker/"

# T005, T006 chạm cùng package chat/message/ → tuần tự
```

## Parallel Example: US1 Frontend

```bash
# Sau khi backend US1 xong (T013-T022) có thể bắt đầu FE song song:
Task: "T023 Test sticker_test.dart"
Task: "T024 Test message_bubble_sticker_test.dart"
Task: "T025 Tạo sticker.dart model"
Task: "T026 Tạo sticker_pack.dart model"

# Sau khi models xong:
Task: "T030 MessageBubbleSticker widget"
Task: "T033 StickerPickerSheet widget basic"
```

---

## Implementation Strategy

### MVP First (US1 only)

1. Phase 1: Setup (T001–T003)
2. Phase 2: Foundational (T004–T012) — **BLOCKS**
3. Phase 3: US1 (T013–T035) — MVP
4. **STOP & VALIDATE**: A↔B test gửi sticker; nếu pass → có thể demo + merge MVP trước.

### Incremental Delivery

1. Setup + Foundational → migration apply, entity sẵn sàng.
2. US1 → Test độc lập, merge → MVP có thể dùng được (1 pack).
3. US2 → Test độc lập, merge → multi-pack.
4. US3 → Test độc lập, merge → tab "Gần đây".
5. Polish → docs + perf smoke.

### Parallel Team Strategy

- Dev A: Foundational + Backend US1 (T004–T022).
- Dev B: Frontend US1 (T023–T035) — bắt đầu sau khi DTO contract của T019 đã commit (mock được response theo OpenAPI yaml).
- Khi MVP merge: Dev A → US2; Dev B → US3 (parallel, khác file).

---

## Notes

- [P] = file khác nhau, an toàn parallel.
- [Story] = trace tới user story cụ thể.
- Test trước impl theo CLAUDE.md (DoD).
- Commit theo Conventional Commits, scope `feat(011)` hoặc `test(011)` / `chore(011)`.
- Migration V12 chỉ apply khi backend khởi động lần đầu sau merge; rollback bằng revert + viết V13 drop.
- Không tạo PR `--no-verify`; nếu hook fail → fix nguyên nhân.
- Sticker asset KHÔNG commit vào repo lớn (>1MB tổng); dùng asset CC0 nhỏ + LFS nếu cần.
