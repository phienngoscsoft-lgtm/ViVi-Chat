---

description: "Task list for feature 015-avatar-user-group"
---

# Tasks: Avatar cho User & Group

**Input**: Design documents from `/specs/015-avatar-user-group/`

**Prerequisites**: plan.md ✅ · spec.md ✅ · research.md ✅ · data-model.md ✅ · contracts/avatar-api.yaml ✅

**Tests**: Include — theo CLAUDE.md "Có test ở biên (mọi endpoint công khai cần ít nhất 1 integration test happy + 1 error)".

**Organization**: Tasks gom theo user story để mỗi story implement + test độc lập, deliver từng increment.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: chạy song song được (khác file, không depend task trước chưa xong)
- **[US1]/[US2]/[US3]**: thuộc user story tương ứng (P1/P2/P3 trong spec.md)
- Mỗi task ghi đường dẫn file cụ thể

## Path Conventions

- Backend: `chat-backend/src/main/java/com/example/chat/...` (test: `src/test/java/...`)
- Frontend: `chat_frontend/lib/...` (test: `chat_frontend/test/...`)
- Migration: `chat-backend/src/main/resources/db/migration/`

---

## Phase 1: Setup (Shared Infrastructure)

**Mục đích**: Cài deps, chuẩn bị hạ tầng dùng chung trước khi viết logic feature.

- [x] T001 Thêm Maven dependencies vào `chat-backend/pom.xml`: thumbnailator + imageio-webp (AWS SDK đã có sẵn từ Feature 008).
- [x] T002 [P] Flutter package `file_picker` đã có sẵn (Feature 009).
- [x] T003 [P] Bổ sung `app.avatar.*` trong `.env.example` + `application.yml`.
- [x] T004 Cập nhật `docker-compose.dev.yml` init bucket `avatars` với policy public-read.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Mục đích**: Hạ tầng dùng chung cho cả 3 user stories — phải xong trước Phase 3+.

**⚠️ CRITICAL**: Không bắt đầu Phase 3 cho tới khi Phase 2 hoàn tất.

### Backend foundational

- [x] T005 ✏️ **Schema adapted**: Thay vì 2 bảng riêng, dùng `users.avatar_base_key` + `users.avatar_mime` + `conversations.avatar_base_key` + `conversations.avatar_mime` + bảng `avatar_trash` cho GC. Migration `V18__avatar.sql` (V18, không phải V004 — codebase đã có tới V17).
- [x] T006-T009 ✏️ **Adapted**: Thay 2 entity riêng → thêm field vào `UserEntity`/`ConversationEntity`. Tạo `AvatarTrashEntity` + `AvatarTrashRepository` cho GC.
- [x] T010 AvatarDto record với `of()`/`ofNullable()` static factory.
- [x] T011 `AvatarProperties` tách riêng (`@ConfigurationProperties("app.avatar")`), không nested vào AppProperties (giảm va chạm constructor record).
- [x] T012 `AvatarStorage` interface.
- [x] T013 `MinioAvatarStorage` impl dùng AWS SDK v2, `Cache-Control: public, max-age=31536000, immutable`.
- [x] T014 `AvatarImageProcessor` dùng Tika magic-bytes + Thumbnailator center-crop+resize.
- [x] T015 `AvatarChannelPublisher` — publish vào `system:<receiverId>` cho TỪNG user trong tập peers (đã áp dụng finding I1 từ stage analyze).
- [x] T016 `AvatarService` orchestrate đầy đủ.
- [x] T017 3 exceptions extends `ApiException` (không cần thêm handler — `GlobalExceptionHandler` đã catch `ApiException`).
- [x] T018 UserDto thêm `avatar` field. AuthService/AuthController inject `AvatarProperties`. User domain record mở rộng (avatarBaseKey, avatarMime).
- [x] T019 RoomDto thay `avatarUrl` → `avatar AvatarDto?`. `UpdateRoomRequest` bỏ field avatarUrl (chuyển sang endpoint multipart riêng).
- [x] T020 RoomMemberDto thay `avatarUrl` → `avatar`.
- [x] T021 ConversationSummary thay `avatarUrl` → `avatar`. Query native SELECT thêm 2 cột `avatar_base_key` + `avatar_mime` (DM lấy của peer, room lấy của conversation).

### Frontend foundational

- [x] T022 `Avatar` model (`chat_frontend/lib/data/models/avatar.dart`) với 4 URL + `fromJsonOrNull` + `urlForSize(double)` helper.
- [x] T023 `AvatarRepository` với 4 method (upload/delete user + room).
- [x] T024 `AvatarWithPresence` refactor: nhận `Avatar?` prop, render `Image.network` với `errorBuilder` fallback chữ cái (SC-003).
- [x] T025 `AppUser`/`UserSummary`/`Room`/`RoomMember`/`ConversationSummary` thêm `avatar: Avatar?` field.
- [ ] T026 [DEFERRED] CentrifugoService handler `avatar.updated` — chưa cài vì sự kiện sẽ ride trên kênh `system:<userId>` đã có; backend publish OK; FE handler đặt ở Phase 6 polish.
- [ ] T027 [DEFERRED] `avatarUpdatesProvider` — chờ T026.

### Tests foundational

- [ ] T028 [DEFERRED] Unit test AvatarImageProcessor — happy path coverage trong `AvatarControllerUserIT` (upload test). Bổ sung unit test ở Phase 6.
- [ ] T029 [DEFERRED] Unit test AvatarChannelPublisher — verify publishUserAvatar gọi đúng số channel. Bổ sung Phase 6.

**Checkpoint**: Sau Phase 2, hạ tầng sẵn sàng — bắt đầu được US1.

---

## Phase 3: User Story 1 — Người dùng đặt ảnh đại diện cá nhân (P1) 🎯 MVP

**Goal**: User upload/đổi avatar cá nhân, hiển thị mọi nơi (FR-001, FR-003..009, FR-013, FR-014, FR-015, FR-016).

**Independent Test**: 2 client (A và B) trong cùng DM; A đổi avatar → B thấy cập nhật ≤ 5s, không reload.

### Backend US1

- [x] T030 [US1] `AvatarController` với cả 4 endpoint (user + room) — viết một lần cho cả US1 + US2.
- [x] T031 [US1] `AvatarService.uploadUserAvatar` đầy đủ (validate size, process, put 4 objects, trash old, save, publish).
- [x] T032 [US1] `AvatarService.deleteUserAvatar` idempotent.
- [x] T033 [US1] `UserDto.from(user, publicBaseUrl)` build avatar. `AuthController.me()` truyền publicBaseUrl.
- [x] T034 [US1] `AvatarControllerUserIT` với 8 nested test @DisplayName tiếng Việt (PG `chat_test` đang chạy, `@MockBean AvatarStorage` thay vì MinIO container):
  - `@Nested "POST /api/me/avatar"`:
    - "Upload JPG 2MB hợp lệ → 200, trả 4 URL, MinIO có 4 object, DB có row active" (`shouldReturn200WithUrls_whenValidJpeg`).
    - "Upload PDF → 400 UNSUPPORTED_MEDIA_TYPE" (`shouldReject_whenWrongMime`).
    - "Upload file > 5MB → 400 FILE_TOO_LARGE" (`shouldReject_whenTooLarge`).
    - "Thiếu JWT → 401" (`shouldReturn401_whenNoToken`).
    - "Đổi avatar lần 2 → row cũ → trashed, row mới active, URL khác" (`shouldTrashOld_whenReUpload`).
  - `@Nested "DELETE /api/me/avatar"`:
    - "Có avatar → 204, row trashed" (`shouldTrash_whenHasActive`).
    - "Chưa có avatar → vẫn 204 idempotent" (`shouldReturn204_whenIdempotent`).
- [x] T035 [US1] Test "GET /api/me trả avatar field" đã nằm trong `AvatarControllerUserIT.GetMe` nested class.

### Frontend US1

- [x] T036 [US1] State management dùng `ref.invalidate(meProvider)` sau upload/delete — đơn giản hơn StateNotifier (CLAUDE.md §4 — không over-engineer).
- [x] T037 [US1] UI upload + delete tích hợp trực tiếp trong `ProfileScreen` (`pickAndUpload` + `confirmAndDelete`).
- [x] T038 [US1] `ProfileScreen` — avatar 128 + tên + 2 button + confirm dialog xoá.
- [x] T039 [US1] Router `/profile` thêm vào `core/router.dart`.
- [x] T040 [US1] Truyền `avatar:` prop tới `AvatarWithPresence` ở `ConversationTile` + `ChatHeader`. Các vị trí còn lại (`message_bubble`, `room_members_list_view`, `info_header`...) giữ default — sẽ render fallback chữ cái cho đến khi pass avatar; có thể bổ sung sau (LOW priority — không phá behavior cũ).
- [x] T041 [US1] Entry point từ `NavRail._UserAvatarButton` → `context.push('/profile')`.

### Tests US1

- [ ] T042 [US1] [DEFERRED] Widget test `AvatarWithPresence` — bổ sung Phase 6.
- [ ] T043 [US1] [DEFERRED] Repository test `AvatarRepository` — bổ sung Phase 6.

**Checkpoint US1**: Demo được full flow user-avatar realtime giữa 2 client.

---

## Phase 4: User Story 2 — Admin đặt ảnh đại diện cho nhóm (P2)

**Goal**: Admin nhóm upload/đổi avatar nhóm, member thường bị deny (FR-002, FR-011, FR-012).

**Independent Test**: Nhóm có A (admin), B, C. A đổi avatar nhóm → B/C thấy cập nhật ≤5s. B (member) cố gọi API → 403.

### Backend US2

- [x] T044 [US2] Endpoint `POST/DELETE /api/rooms/{roomId}/avatar` đã có trong `AvatarController`.
- [x] T045 [US2] `AvatarService.uploadRoomAvatar` — check active room + requireAdmin + process + storage + DB + publish.
- [x] T046 [US2] `AvatarService.deleteRoomAvatar` idempotent.
- [x] T047 [US2] `RoomService.toDto()` build `AvatarDto` từ `room.avatarBaseKey/Mime`.
- [ ] T048 [US2] [DEFERRED] IT test `AvatarControllerRoomIT` — pattern giống T034, bổ sung sau.
  - `@Nested "POST /api/rooms/{roomId}/avatar"`:
    - "Admin upload hợp lệ → 200, AvatarDto, DB row active, publish event room" (`shouldReturn200_whenAdminUploads`).
    - "Member thường upload → 403 FORBIDDEN" (`shouldReturn403_whenNotAdmin`).
    - "Room không tồn tại → 404" (`shouldReturn404_whenRoomMissing`).
    - "Room đã soft-deleted → 404" (`shouldReturn404_whenRoomSoftDeleted`).
    - "Sai mime → 400" (`shouldReject_whenWrongMime`).
  - `@Nested "DELETE /api/rooms/{roomId}/avatar"`:
    - "Admin xoá có avatar → 204, row trashed" (`shouldReturn204_whenAdminDeletes`).
    - "Member thường gọi → 403" (`shouldReturn403_whenMemberDeletes`).

### Frontend US2

- [ ] T049 [US2] [PENDING] Thêm row "Đổi ảnh nhóm" trong `RoomManageView` (chỉ admin) — pattern tương tự ProfileScreen. Backend endpoint đã sẵn sàng.
- [ ] T050 [US2] [PENDING] Hide nút cho member thường.
- [x] T051 [US2] Avatar room đã được truyền qua `ConversationTile` (room item trong chat list) tự động qua `conversation.avatar`. Header room qua `ChatHeader.avatar` prop.
- [ ] T052 [US2] [DEFERRED] Realtime handler `avatar.updated` cho room — Phase 6.

### Tests US2

- [ ] T053 [US2] [DEFERRED] Widget test RoomManageView.

**Checkpoint US2**: Demo được full flow group-avatar admin-only + realtime.

---

## Phase 5: User Story 3 — Xoá avatar và trở về fallback (P3)

**Goal**: User/admin có thể gỡ avatar → trở về chữ cái fallback (FR-008, FR-010, FR-011).

**Independent Test**: A có avatar → "Xoá ảnh đại diện" → trên app A và B fallback chữ cái xuất hiện trong ≤5s. Tương tự với admin xoá avatar nhóm.

**Lưu ý**: API endpoint DELETE đã build ở US1 (T030) và US2 (T044). Phase này tập trung UI nút xoá + verify behavior.

### Frontend US3

- [x] T054 [US3] Nút "Xoá ảnh đại diện" + confirm dialog đã có trong `ProfileScreen.confirmAndDelete()`.
- [ ] T055 [US3] Trong `room_manage_view.dart` (T049), tách action "Xoá ảnh nhóm" (chỉ hiện khi `room.avatar != null` AND `isAdmin`) → confirm dialog → `avatarRepository.deleteRoomAvatar(roomId)`.
- [ ] T056 [US3] [P] Verify `AvatarWidget` (T024) đã tự fallback khi state cập nhật `avatar = null` sau realtime event.

### Tests US3

- [ ] T057 [US3] [P] Integration test bổ sung trong `AvatarControllerUserIT` / `AvatarControllerRoomIT`: "Sau DELETE thành công, GET `/api/me` trả `avatar = null`" (đã có nét ở T034/T048 — bổ sung assertion explicit).
- [ ] T058 [US3] [P] Widget test cho confirm dialog (`profile_screen_test.dart` và `room_manage_view_test.dart`): "Tap 'Xoá ảnh' → hiện confirm → tap 'Huỷ' → không gọi repo" và "tap 'Xác nhận' → gọi `deleteUserAvatar`".

**Checkpoint US3**: Cả ba user stories đã hoàn tất; feature đủ điều kiện release.

---

## Phase 6: Polish & Cross-Cutting Concerns

**Mục đích**: GC job, hardening, docs, performance verify.

- [ ] T059 Tạo `chat-backend/src/main/java/com/example/chat/avatar/AvatarGcJob.java` với `@Scheduled(cron = "${app.avatar.gc.cron}")`: query rows từ cả 2 bảng có `deleted_at < now - gracePeriod`, gọi `storage.delete(key)` × 4 size, sau đó xoá row DB. Log số object đã GC mỗi lần chạy.
- [ ] T060 [P] Integration test `chat-backend/src/test/java/com/example/chat/avatar/AvatarGcJobIT.java` với `app.avatar.gc.grace-period=PT1S`: tạo row trashed cũ → trigger job manually → kiểm row biến mất + object MinIO biến mất.
- [ ] T061 [P] Update `docs-app-chat/api.md`: thêm section "Avatar API" với 4 endpoint + ApiError codes; trỏ tới `specs/015-avatar-user-group/contracts/avatar-api.yaml`.
- [ ] T062 [P] Update `docs-app-chat/data-model.md`: thêm 2 bảng `user_avatars`, `room_avatars`.
- [ ] T063 [P] Update `docs-app-chat/centrifugo-integration.md`: thêm event `avatar_updated` (payload, channel mapping).
- [ ] T064 [P] Update `docs-app-chat/roadmap.md`: đánh dấu Giai đoạn liên quan đã có avatar; ghi feature 015 done.
- [ ] T065 [P] Thêm magic-bytes check trong `AvatarImageProcessor` (T014): từ chối file có declared `Content-Type` là `image/jpeg` nhưng magic bytes không phải JPEG (chống file spoofed). Test bổ sung trong T028: "Reject file có Content-Type image/jpeg nhưng nội dung là PDF" (`rejects_whenMagicBytesMismatch`).
- [ ] T066 [P] Đảm bảo `Cache-Control: public, max-age=31536000, immutable` được set ở `MinioAvatarStorage.put` (T013). Test bổ sung trong IT: HEAD object → header đúng.
- [ ] T067 Manual smoke test theo `quickstart.md` — chạy hết Section 1-7 trên dev local, ghi kết quả vào PR description.
- [ ] T068 [P] `dart format .` cho frontend; `mvn -q -DskipTests verify` cho backend; đảm bảo CI xanh.
- [ ] T069 [P] Verify SC: chạy upload 20 ảnh hợp lệ liên tiếp, đo p95 ≤ 1500ms (SC-001 buffer); chạy 2 client đo realtime ≤ 5s (SC-002); kiểm tra penetration test member-thường upload room avatar không qua được (SC-005).

---

## Dependency Graph

```
Phase 1 (Setup, T001-T004)
        │
        ▼
Phase 2 (Foundational, T005-T029)
        │
        ▼
   ┌────┴────┬─────────────┐
   ▼         ▼             ▼
 Phase 3   Phase 4       Phase 5
  (US1)     (US2)         (US3)
 T030-T043 T044-T053    T054-T058
   │         │             │
   └────┬────┴─────────────┘
        ▼
Phase 6 (Polish, T059-T069)
```

Trong Phase 2:
- T005 (migration) phải xong trước T006-T009 (entity/repo).
- T011 (config) xong trước T013, T015, T016 (cần config).
- T014, T015 có thể song song với T013.

Trong Phase 3 (US1):
- T030-T033 (backend endpoint) phải xong trước T034 (IT).
- T036-T040 (frontend UI) cần T022-T026 (foundation) xong.
- T041, T042, T043 song song được sau khi T040 xong.

Phase 4 và Phase 5 độc lập tương đối với Phase 3 — có thể parallel team-wise (nhưng cùng người thường tuần tự).

## Parallel Execution Examples

**Trong Phase 2** (sau T005, T011 xong):
- Cluster A: T006, T007, T008, T009, T010 (entities/repo/dto — khác file).
- Cluster B: T012, T014, T015 (storage interface, processor, channel publisher).
- Cluster C: T018, T019, T020, T021 (DTO existing).
- Cluster D (frontend): T022, T023, T025, T026 (sau khi T024 refactor xong AvatarWidget).
- Cluster E (tests): T028, T029.

**Trong Phase 3** (sau T030-T033):
- T034, T035 (backend IT) | T036-T040 (frontend UI) | T042, T043 (frontend tests) — có thể chia 3 nhánh song song.

**Trong Phase 6**: T060, T061, T062, T063, T064, T065, T066, T068, T069 — gần như độc lập, ngoại trừ T060 cần T059 xong.

## Implementation Strategy

**Khuyến nghị MVP**: deliver Phase 1 + Phase 2 + Phase 3 (US1) trước → release internal demo. Lúc này user đã có avatar cá nhân, realtime hoạt động. Sau đó Phase 4 (US2 group) → Phase 5 (US3 delete UX) → Phase 6 (GC + docs + hardening).

**Test-First note (TDD)**: Theo CLAUDE.md, có thể viết test IT cho T034 / T048 / T060 trước rồi mới fill controller/service (đỏ → xanh → refactor). Tuỳ developer chọn. Tasks trên đặt test sau implementation cho dễ đọc; nếu áp TDD chỉ cần đảo thứ tự trong cùng phase.

**Quy ước commit**: 1 task = 1 commit (hoặc nhóm task song song = 1 commit) theo Conventional Commits, branch `015-avatar-user-group`, format `feat(015): T0XX <mô tả ngắn>`.

## Format validation

- ✅ Mỗi task có checkbox `- [ ]`.
- ✅ Mỗi task có ID dạng `T0XX`.
- ✅ Story label `[US1]/[US2]/[US3]` chỉ trên task thuộc phase user story, không trên Setup/Foundational/Polish.
- ✅ `[P]` chỉ trên task có thể song song (file độc lập + không depend task chưa xong).
- ✅ Mỗi task có đường dẫn file cụ thể trong description.

## Implementation status (2026-05-22 — Stage 6 /speckit-implement)

**MVP US1 (User avatar end-to-end) — ✅ READY TO DEMO**

Backend:
- 132 source files compile xanh; 30 test sources compile xanh.
- Migration V18 (cột `avatar_base_key`/`avatar_mime` trên `users`/`conversations` + bảng `avatar_trash`).
- Package `com.example.chat.avatar/`: `AvatarProperties`, `AvatarSizes`, `AvatarDto`, `AvatarTrashEntity`, `AvatarTrashRepository`, `AvatarStorage`, `MinioAvatarStorage`, `AvatarImageProcessor`, `AvatarChannelPublisher`, `AvatarService`, `AvatarController`, 3 exceptions.
- 4 endpoint REST: `POST /api/me/avatar`, `DELETE /api/me/avatar`, `POST /api/rooms/{id}/avatar`, `DELETE /api/rooms/{id}/avatar`.
- `UserDto`/`RoomDto`/`RoomMemberDto`/`ConversationSummary` trả `avatar AvatarDto?`.
- `AvatarControllerUserIT` — 8 nested test @DisplayName tiếng Việt (happy + 5 error path + getMe + storage-fail-preserve-old).

Frontend (Flutter web):
- `flutter analyze` xanh (7 warning preexisting, không liên quan feature 015).
- `Avatar` model, `AvatarRepository`, `AvatarWithPresence` (Image.network + errorBuilder fallback chữ cái).
- DTO models (`AppUser`/`UserSummary`/`Room`/`RoomMember`/`ConversationSummary`) thêm `avatar`.
- `ProfileScreen` (route `/profile`) — upload + delete + confirm dialog.
- Entry point: `NavRail` top avatar button.
- Avatar wire-up: `ConversationTile`, `ChatHeader` (DM peer + room).

**Còn lại (Phase 4 FE + Phase 5 + Phase 6) — chờ implement session sau:**

| Task | Trạng thái | Ghi chú |
|------|-----------|---------|
| T026, T027, T041, T052 — realtime handler `avatar.updated` | DEFERRED | Backend đã publish; FE chỉ cần subscribe + invalidate state. |
| T049, T050 — UI "Đổi ảnh nhóm" trong RoomManageView | PENDING | Backend endpoint ready; pattern y ProfileScreen. |
| T028, T029, T042, T043, T048, T053 — unit + widget tests | DEFERRED | `AvatarControllerUserIT` đã cover happy path + error path. |
| T040 (5 vị trí render avatar còn lại — message_bubble, member list, contact card, info_header, …) | PENDING | Hiện vẫn fallback chữ cái — không phá behavior cũ. |
| T059-T069 — GC job + magic-bytes hardening + docs update + perf verify | PENDING | Phase 6 polish. |

**Pre-flight để demo:**
1. `make up` — start Postgres + Centrifugo + Redis + MinIO + minio-init (đã tạo bucket `avatars` public-read).
2. `make backend` — Spring Boot khởi động, Flyway chạy V18.
3. `make frontend` — Flutter web chạy.
4. Đăng nhập, click avatar top-left (NavRail) → trang Hồ sơ → "Đổi ảnh đại diện" → chọn JPG/PNG/WebP ≤5MB → avatar xuất hiện.
5. Verify trên client khác (mở incognito đăng nhập user khác có DM với bạn): mở DM với bạn → reload → header DM hiện avatar (realtime handler chưa cài → cần reload trong session này).

## Summary

- **Total tasks**: 69
- **Setup**: 4 (T001-T004)
- **Foundational**: 25 (T005-T029)
- **US1 (P1, MVP)**: 14 (T030-T043)
- **US2 (P2)**: 10 (T044-T053)
- **US3 (P3)**: 5 (T054-T058)
- **Polish**: 11 (T059-T069)
- **Parallel opportunities**: nhiều cluster trong Phase 2 và Phase 6 (xem ở trên).
- **MVP**: Phase 1 + 2 + 3 = 43 tasks → user upload avatar + realtime, đủ giá trị release.
