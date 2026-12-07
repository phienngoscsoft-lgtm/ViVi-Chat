---
description: "Task list — Feature 013 Conversation Info Panel"
---

# Tasks: Panel "Thông tin hội thoại" (Conversation Info Panel)

**Input**: Design documents từ `/specs/013-conversation-info-panel/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/conversation-info-api.yaml](contracts/conversation-info-api.yaml), [quickstart.md](quickstart.md).

**Tests**: BẮT BUỘC theo CLAUDE.md gate G7 — mỗi endpoint công khai có ít nhất 1 IT (happy + 1 error), URL extractor có unit test. Frontend có 3 widget test cho widget mới.

**Organization**: Task gộp theo user story; cùng story có thể chạy song song khi `[P]` (file khác nhau).

## Format: `[ID] [P?] [Story?] Description`

- **[P]**: parallelizable (file khác nhau, không phụ thuộc nhau).
- **[Story]**: thuộc user story nào (US1..US4). Setup/Foundational/Polish KHÔNG có Story label.

## Path conventions

- Backend: `chat-backend/src/main/java/com/example/chat/...` + `chat-backend/src/test/java/...`
- Frontend: `chat_frontend/lib/...` + `chat_frontend/test/...`
- Migration: `chat-backend/src/main/resources/db/migration/`

---

## Phase 1: Setup

Không có công việc setup mới — repo đã có toàn bộ hạ tầng (Maven, Flyway, Flutter, Riverpod, go_router) từ feature 001-012.

---

## Phase 2: Foundational (Blocking prerequisites)

**Purpose**: Hạ tầng schema + utility + shell layout dùng chung cho tất cả 4 user story. KHÔNG có US nào bắt đầu trước khi xong Phase 2.

- [x] T001 Tạo migration `chat-backend/src/main/resources/db/migration/V14__conversation_member_pin_mute.sql` (ALTER TABLE thêm `pinned_at`, `muted_until` + index `idx_conv_members_user_pinned`) theo [data-model.md §1](data-model.md).
- [x] T002 [P] Tạo migration `chat-backend/src/main/resources/db/migration/V15__messages_has_url.sql` (ALTER TABLE thêm `has_url BOOLEAN NOT NULL DEFAULT FALSE`, `first_url TEXT` + partial index `idx_messages_conv_has_url_created`).
- [x] T003 Sửa `chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationMemberEntity.java`: thêm field `Instant pinnedAt`, `Instant mutedUntil` + helper `isPinned()`, `isMutedNow()`.
- [x] T004 [P] Sửa `chat-backend/src/main/java/com/example/chat/chat/message/MessageEntity.java`: thêm field `boolean hasUrl`, `String firstUrl` map với cột mới.
- [x] T005 [P] Tạo utility mới `chat-backend/src/main/java/com/example/chat/chat/message/UrlExtractor.java` (static `firstUrlIn(String)`, `containsUrl(String)`, regex `https?://[^\s)]+` case-insensitive).
- [x] T006 [P] Tạo unit test `chat-backend/src/test/java/com/example/chat/chat/message/UrlExtractorTest.java` — 10+ case (`@Nested`: rỗng/null, 1 URL, nhiều URL, URL trong markdown link, URL trong code block, URL có query+anchor, URL cuối câu có dấu chấm, URL trong ngoặc, URL không có scheme → không bắt, mixed nội dung), DisplayName tiếng Việt theo CLAUDE.md.
- [x] T007 Tạo route mới trong `chat_frontend/lib/core/router.dart`: thêm path `/chat/:conversationId/info` map sang `ConversationInfoScreen` (sẽ tạo ở T040). Reuse existing redirect/auth guard.
- [x] T008 [P] Sửa `chat_frontend/lib/features/chat/chat_shell.dart`: thay layout bằng `LayoutBuilder`; nếu `constraints.maxWidth >= 1024` → Row 3 cột (ConversationsList | ChatScreen | InfoPanel) với panel ẩn/hiện theo Riverpod state; ngược lại giữ navigation hiện tại (1 cột). Breakpoint constant `kInfoPanelMinWidth = 1024`.
- [x] T009 [P] Tạo Riverpod provider `chat_frontend/lib/features/chat/info/conversation_info_state.dart` với 5 provider skeleton (rỗng, sẽ implement ở các US): `infoPanelOpenProvider` (StateProvider<bool>), `conversationInfoProvider` (FutureProvider.autoDispose.family), `conversationMediaProvider`, `conversationFilesProvider`, `conversationLinksProvider`, `sectionExpandedProvider` (family).

**Checkpoint**: Foundation ready — schema mới, entity ánh xạ, utility URL, layout shell responsive, providers skeleton. US1-US4 có thể bắt đầu song song.

---

## Phase 3: User Story 1 — Mở panel & quản lý nhanh (Priority: P1) 🎯 MVP

**Goal**: Người dùng mở được panel info từ ChatScreen, thấy header (avatar/tên/@username/online), tap pin/mute và thấy phản hồi trên danh sách conversations. Nút "Tạo nhóm" disabled.

**Independent Test**: Theo [quickstart.md §4 US1](quickstart.md) — pin một conversation → lên đầu list; mute 1h → icon mute + badge grey-out; tap "Tạo nhóm" → toast "Sắp ra mắt".

### Backend — Info endpoint

- [x] T010 [P] [US1] Tạo `chat-backend/src/main/java/com/example/chat/chat/conversation/info/ConversationInfoDtos.java` với 2 record: `PeerDto`, `ConversationInfoDto` (theo [data-model.md §3](data-model.md)).
- [x] T011 [US1] Tạo `chat-backend/src/main/java/com/example/chat/chat/conversation/info/ConversationInfoService.java`: method `getInfo(long userId, long conversationId)` — verify membership (403 nếu không phải), load peer (chỉ DM 1-1, peer = member khác), load pin/mute từ `ConversationMemberEntity`, đếm `mediaCount/fileCount/linkCount` qua 3 count query (xem [data-model.md §4.4](data-model.md)).
- [x] T012 [US1] Tạo `chat-backend/src/main/java/com/example/chat/chat/conversation/info/ConversationInfoController.java`: `GET /api/conversations/{conversationId}/info` gọi service, trả `ConversationInfoDto`. Trích `userId` từ `Authentication` (pattern hiện có).
- [x] T013 [US1] Tạo integration test `chat-backend/src/test/java/com/example/chat/chat/conversation/info/ConversationInfoControllerIT.java` với `@Nested`: (1) "Thành viên xem info → 200 + counters chính xác", (2) "Không phải member → 403 FORBIDDEN", (3) "Conversation không tồn tại → 404", (4) "Counters loại tin recall và deleted". DisplayName tiếng Việt + comment FR-trace.

### Backend — Preferences endpoint (pin/mute)

- [x] T014 [P] [US1] Tạo `chat-backend/src/main/java/com/example/chat/chat/conversation/preferences/ConversationPreferencesDtos.java` với 4 record: `PinRequest`, `MuteRequest`, `PinResponse`, `MuteResponse`.
- [x] T015 [US1] Tạo `chat-backend/src/main/java/com/example/chat/chat/conversation/preferences/ConversationPreferencesService.java`: method `setPin(userId, convId, pinned)` (set `pinned_at` = now / null), `setMute(userId, convId, durationMinutes)` — null=unmute, -1=year 9999, >0=now+minutes; verify membership; validate `durationMinutes` (null, -1, hoặc 1..43200). Reject `0` hoặc negative khác `-1` → 400 BAD_REQUEST.
- [x] T016 [US1] Tạo `chat-backend/src/main/java/com/example/chat/chat/conversation/preferences/ConversationPreferencesController.java`: 2 endpoint `PUT /api/conversations/{id}/pin`, `PUT /api/conversations/{id}/mute` với `@Valid`.
- [x] T017 [US1] Tạo IT `chat-backend/src/test/java/com/example/chat/chat/conversation/preferences/ConversationPreferencesControllerIT.java` với `@Nested`: Pin (toggle on/off, idempotent), Mute (4 cases: 60 min, -1 forever, null unmute, 999999 invalid → 400), 403 cho non-member, **per-user verify** (user A pin không ảnh hưởng user B — FR-035 / SC-007).

### Backend — Cập nhật endpoint hiện có

- [x] T018 [US1] Sửa `chat-backend/src/main/java/com/example/chat/chat/conversation/ConversationsController.java` + service tương ứng để trả thêm `isPinned`, `mutedUntil` trong `ConversationSummary`; sort theo `cm.pinned_at DESC NULLS LAST, c.last_message_at DESC` (xem [data-model.md §4.5](data-model.md)).
- [x] T019 [US1] Sửa hoặc thêm test cho `ConversationsControllerIT`: thêm `@Nested` "Sort theo pin": chuẩn bị 3 conversation, pin 1 cái ở giữa → kiểm tra item pin lên đầu, hai cái còn lại sort theo last_message_at.

### Frontend — Model + Repository

- [x] T020 [P] [US1] Tạo `chat_frontend/lib/data/models/conversation_info.dart` với class `ConversationInfo` (conversationId, type, peer, isPinned, pinnedAt, mutedUntil, mediaCount, fileCount, linkCount) + `fromJson` mirror DTO BE.
- [x] T021 [P] [US1] Sửa `chat_frontend/lib/data/models/conversation_summary.dart` (hoặc `chat_repository.dart` nếu summary đang inline): thêm field `bool isPinned`, `DateTime? mutedUntil`, helper `bool isMutedNow()` so sánh với `DateTime.now()`.
- [x] T022 [US1] Mở rộng `chat_frontend/lib/data/chat_repository.dart` với 3 method: `Future<ConversationInfo> getConversationInfo(int id)`, `Future<void> pinConversation(int id, bool pinned)`, `Future<void> muteConversation(int id, int? durationMinutes)`. Reuse `apiClient` (đã có auth interceptor).

### Frontend — Riverpod state

- [x] T023 [US1] Implement đầy đủ `conversation_info_state.dart` (đã skeleton ở T009): `conversationInfoProvider.family(int)` gọi `repo.getConversationInfo`; helper `pinConversation(ref, id, pinned)` gọi repo + `ref.invalidate(conversationsProvider)` để re-sort; tương tự cho `muteConversation`.

### Frontend — UI

- [x] T024 [P] [US1] Tạo widget `chat_frontend/lib/features/chat/info/widgets/info_header.dart`: hiển thị avatar lớn (CircleAvatar 80px), tên hiển thị (TextStyle headline), @username (caption), trạng thái online (chấm xanh nếu `peer.online`), icon `Icons.edit` ở trạng thái disabled với tooltip "Sắp ra mắt" (gọi sang feature 016).
- [x] T025 [P] [US1] Tạo widget `chat_frontend/lib/features/chat/info/widgets/info_section.dart`: generic `Card` với header (icon + title + chevron) collapsible; tham số `String title`, `IconData icon`, `Widget child`, `bool expanded`, `VoidCallback onToggle`. Chỉ là khung — chưa biết section nào.
- [x] T026 [P] [US1] Tạo widget `chat_frontend/lib/features/chat/info/widgets/empty_state.dart`: text trung tâm với padding chuẩn (`EdgeInsets.all(24)`), color disabled. Tham số `String message`.
- [x] T027 [P] [US1] Tạo widget `chat_frontend/lib/features/chat/info/widgets/mute_duration_sheet.dart`: `showModalBottomSheet` trả `int?`:  4 ListTile (60, 240, 480, -1) + "Bỏ tắt thông báo" (null) conditional khi `isMuted=true`. Icon, tiêu đề tiếng Việt.
- [x] T028 [US1] Tạo widget `chat_frontend/lib/features/chat/info/widgets/info_quick_actions.dart`: Row 3 nút tròn (Tắt thông báo / Ghim hội thoại / Tạo nhóm). Mute tap → mở `mute_duration_sheet` → gọi `muteConversation`. Pin tap → toggle `pinConversation`. CreateGroup tap → `ScaffoldMessenger.showSnackBar` "Sắp ra mắt" với debounce (sử dụng `DateTime.now()` so sánh last-tap, 2s).
- [x] T029 [US1] Tạo widget chính `chat_frontend/lib/features/chat/info/conversation_info_panel.dart`: nhận `conversationId`, consume `conversationInfoProvider.family`, render header + quick actions + 3 InfoSection placeholder (Media, File, Link sẽ implement ở US2/US3/US4). Loading skeleton + error state.
- [x] T030 [US1] Tạo screen `chat_frontend/lib/features/chat/info/conversation_info_screen.dart` (route fullscreen mobile): `Scaffold` với AppBar "Thông tin hội thoại" + nút back, body = `ConversationInfoPanel`.
- [x] T031 [US1] Sửa `chat_frontend/lib/features/chat/chat_screen.dart`: thêm `IconButton(Icons.info_outline)` (hoặc icon ô vuông) bên phải AppBar; on-tap: nếu màn rộng (LayoutBuilder + breakpoint) → toggle `infoPanelOpenProvider`; nếu màn hẹp → `context.push('/chat/$id/info')`.
- [x] T032 [US1] Sửa `chat_frontend/lib/features/chat/chat_shell.dart` (đã layout 3 cột ở T008): khi `infoPanelOpenProvider == true` và màn rộng, hiển thị `ConversationInfoPanel(conversationId: activeId)` ở cột 3; ngược lại cột 3 ẩn (`SizedBox.shrink`).
- [x] T033 [US1] Sửa `chat_frontend/lib/features/chat/conversations_screen.dart` (hoặc widget `ConversationListItem` tương ứng): hiển thị icon pin `Icons.push_pin` ở góc trên-phải nếu `isPinned`, icon mute `Icons.notifications_off_outlined` ở trailing nếu `isMutedNow()`, grey-out badge unread (giảm opacity 0.5) khi đang mute.

### Frontend — Widget test

- [x] T034 [P] [US1] Tạo `chat_frontend/test/features/chat/info/info_section_test.dart`: verify collapse/expand chevron + hide/show child. Mock `expanded` callback.
- [x] T035 [P] [US1] Tạo `chat_frontend/test/features/chat/info/mute_duration_sheet_test.dart`: verify 4 option luôn hiện, "Bỏ tắt thông báo" chỉ hiện khi `isMuted=true`.

**Checkpoint US1**: Panel mở được, header đúng, pin/mute hoạt động per-user, "Tạo nhóm" hiện toast, conversation list re-sort + hiển thị badge.

---

## Phase 4: User Story 2 — Ảnh / Video gallery (Priority: P2)

**Goal**: Section "Ảnh/Video" hiển thị 8 thumbnail mới nhất + "Xem tất cả" mở screen paginated. Video có icon play overlay.

**Independent Test**: Theo [quickstart.md §4 US2](quickstart.md). Gửi >8 ảnh/video → mở panel → thấy 8 thumb + nút "Xem tất cả" enable.

### Backend

- [x] T036 [P] [US2] Tạo `chat-backend/src/main/java/com/example/chat/chat/conversation/media/ConversationMediaDtos.java` với record `MediaItemDto`, `FileItemDto`, `LinkItemDto`, `PageDto<T>` (theo [data-model.md §3](data-model.md)).
- [x] T037 [US2] Tạo `ConversationMediaService.java` cùng package: method `listMedia(userId, convId, MediaType type, int limit, Instant before)` — verify membership; query `messages` WHERE `content_type IN (image, video [theo type])` + `recalled_at IS NULL` + `deleted_at IS NULL` + (`before` cursor) ORDER BY `created_at DESC` LIMIT `limit`; trả `PageDto` với `nextBefore` = `items.last.createdAt` nếu items.size == limit.
- [x] T038 [US2] Trong `ConversationMediaController.java` (file mới): `GET /api/conversations/{id}/media?type&limit&before`. Default `type=both, limit=8`. Validate `limit` 1..50.
- [x] T039 [US2] Mở rộng `MessageRepository` (đã có) với query method (JPQL hoặc `@Query` native) phục vụ list media. Naming rõ: `findRecentMediaForConversation(...)`.
- [x] T040 [US2] Tạo IT `ConversationMediaControllerIT.java` với `@Nested`: (1) "8 media gần nhất theo type=both", (2) "type=image chỉ ảnh", (3) "type=video chỉ video", (4) "Pagination với before cursor → trả tin cũ hơn", (5) "Loại tin recall + deleted", (6) "403 cho non-member", (7) "Conversation rỗng → items=[] + nextBefore=null".

### Frontend

- [x] T041 [P] [US2] Tạo model `chat_frontend/lib/data/models/shared_item.dart` với class `MediaItem` (messageId, senderId, contentType, url, mime, width, height, durationMs, createdAt) + `Page<T>` (items, nextBefore).
- [x] T042 [US2] Mở rộng `ChatRepository.listConversationMedia(int convId, {String? type, int limit, DateTime? before})`. Trả `Page<MediaItem>`.
- [x] T043 [US2] Trong `conversation_info_state.dart`, implement `conversationMediaProvider.family((conversationId, type))` — preview 8 đầu; helper `mediaGalleryControllerProvider` cho fullscreen paginated.
- [x] T044 [P] [US2] Tạo widget `chat_frontend/lib/features/chat/info/widgets/media_grid.dart`: `GridView.count(crossAxisCount: 4)` 8 ô (kích thước square). Mỗi ô = thumbnail (cache image) + video overlay play icon (góc dưới-phải) nếu `contentType=video`. Empty state nếu items rỗng (`EmptyState(message: "Chưa có Ảnh/Video được chia sẻ trong hội thoại này")`).
- [x] T045 [P] [US2] Tạo screen `chat_frontend/lib/features/chat/info/media_gallery_screen.dart`: AppBar "Ảnh & Video", body GridView paginated (lazy load khi cuộn tới cuối với `before = items.last.createdAt`).
- [x] T046 [US2] Sửa `conversation_info_panel.dart`: gắn `InfoSection(title: "Ảnh/Video")` với child là `MediaGrid` + button "Xem tất cả" (chỉ enable khi `info.mediaCount > 8`); tap → `context.push('/chat/$id/info/media')` hoặc dialog tuỳ device width.
- [x] T047 [US2] Sửa `router.dart`: thêm sub-route `/chat/:id/info/media` map `MediaGalleryScreen`.
- [x] T048 [P] [US2] Tạo widget test `chat_frontend/test/features/chat/info/media_grid_test.dart`: verify 8 thumb render với mix image/video, video có icon play overlay; empty state khi items rỗng.

**Checkpoint US2**: Section Ảnh/Video render 8 thumb + button + screen paginated hoạt động.

---

## Phase 5: User Story 3 — File (Priority: P3)

**Goal**: Section "File" hiển thị 5 file gần nhất + "Xem tất cả" screen paginated.

**Independent Test**: Theo [quickstart.md §4 US3](quickstart.md). Gửi >5 file → mở panel → 5 dòng file + "Xem tất cả".

### Backend

- [x] T049 [US3] Mở rộng `ConversationMediaService.java`: method `listFiles(userId, convId, int limit, Instant before)` — query WHERE `content_type = 'file'` (xem [data-model.md §4.2](data-model.md)).
- [x] T050 [US3] Trong `ConversationMediaController.java`: thêm `GET /api/conversations/{id}/files?limit&before`. Default `limit=5`.
- [x] T051 [US3] Mở rộng IT `ConversationMediaControllerIT.java` với `@Nested` "Files": happy 5 file, pagination, empty, 403.

### Frontend

- [x] T052 [P] [US3] Mở rộng `shared_item.dart` thêm class `FileItem` (messageId, senderId, name, url, mime, sizeBytes, createdAt).
- [x] T053 [US3] Mở rộng `ChatRepository.listConversationFiles(...)` trả `Page<FileItem>`.
- [x] T054 [US3] Implement `conversationFilesProvider.family(int convId)` trong `conversation_info_state.dart`.
- [x] T055 [P] [US3] Tạo widget `chat_frontend/lib/features/chat/info/widgets/file_list_preview.dart`: list 5 `ListTile` với icon mime (helper map mime → icon: pdf, doc, xls, zip, generic), title=name, subtitle="size · dd/MM". Empty state nếu rỗng.
- [x] T056 [P] [US3] Tạo screen `chat_frontend/lib/features/chat/info/files_screen.dart`: AppBar "File", body ListView paginated.
- [x] T057 [US3] Sửa `conversation_info_panel.dart`: thêm `InfoSection(title: "File")` với child `FileListPreview`. Button "Xem tất cả" enable khi `info.fileCount > 5`.
- [x] T058 [US3] Sửa `router.dart`: thêm `/chat/:id/info/files`.
- [x] T059 [US3] Tap file → reuse handler hiện có của message bubble file (mở/tải): gọi `url_launcher` hoặc helper hiện có trong repo (tham khảo `message_bubble_image.dart` để xác định pattern).

**Checkpoint US3**: Section File render 5 item, nút "Xem tất cả" mở screen paginated, tap mở/tải file.

---

## Phase 6: User Story 4 — Link (Priority: P3)

**Goal**: Section "Link" hiển thị 5 link gần nhất + "Xem tất cả". Backend tự extract URL tại write-time.

**Independent Test**: Theo [quickstart.md §4 US4](quickstart.md). Gửi mix tin có/không có URL → chỉ tin có scheme `https?://` xuất hiện.

### Backend — Integrate UrlExtractor vào DmService

- [x] T060 [US4] Sửa `chat-backend/src/main/java/com/example/chat/chat/dm/DmService.java` method `sendDm`: trước khi save message, nếu `content_type == TEXT` và `text != null`, gọi `UrlExtractor.firstUrlIn(text)`. Nếu trả không null → set `message.hasUrl = true, message.firstUrl = matched`. Không thay đổi luồng cho IMAGE/VIDEO/FILE/STICKER/CONTACT (vẫn có thể chứa caption nhưng spec FR-024 chỉ áp dụng cho TEXT — verify lại theo spec; nếu caption thì áp dụng cho mọi content có text). Quyết định: áp dụng cho **mọi tin có `text` không null** để khớp với edge case "ảnh có caption chứa link" (FR-008 US4).
- [x] T061 [US4] Backfill (one-time script trong migration hoặc Service `@PostConstruct`?): KHÔNG cần — feature 013 không backfill tin cũ. Add comment trong DmService giải thích quyết định + ghi chú trong [quickstart.md](quickstart.md) "tin cũ trước feature 013 không xuất hiện ở Link section". (Đã ghi A8 trong spec).
- [x] T062 [US4] Sửa existing `DmServiceTest` (hoặc tạo mới): test verify tin "TEXT có URL" set `hasUrl=true, firstUrl=...`; tin "TEXT không URL" giữ `hasUrl=false`; tin "IMAGE với caption có URL" set `hasUrl=true`.

### Backend — Link endpoint

- [x] T063 [US4] Mở rộng `ConversationMediaService.java`: method `listLinks(userId, convId, int limit, Instant before)` — query WHERE `has_url = true` (xem [data-model.md §4.3](data-model.md)).
- [x] T064 [US4] Trong `ConversationMediaController.java`: thêm `GET /api/conversations/{id}/links?limit&before`. Default `limit=5`.
- [x] T065 [US4] Helper trong service / DTO mapping: rút `domain` từ `first_url` (URI parse → host); snippet = substring `text` 80 ký tự đầu.
- [x] T066 [US4] Mở rộng IT `ConversationMediaControllerIT.java` với `@Nested` "Links": (1) "5 link mới nhất", (2) "Tin nhiều URL chỉ xuất hiện 1 lần với first_url", (3) "Tin không có scheme http(s) không xuất hiện", (4) "Tin recalled bị loại", (5) "Ảnh có caption URL vẫn xuất hiện ở Link section".

### Frontend

- [x] T067 [P] [US4] Mở rộng `shared_item.dart` thêm class `LinkItem` (messageId, senderId, url, domain, snippet, createdAt).
- [x] T068 [US4] Mở rộng `ChatRepository.listConversationLinks(...)` trả `Page<LinkItem>`.
- [x] T069 [US4] Implement `conversationLinksProvider.family(int convId)`.
- [x] T070 [P] [US4] Tạo widget `chat_frontend/lib/features/chat/info/widgets/link_list_preview.dart`: 5 `ListTile` (icon `Icons.link`, title=domain, subtitle=url rút gọn (max 40 ký tự với `…`), trailing="dd/MM"). Empty state nếu rỗng.
- [x] T071 [P] [US4] Tạo screen `chat_frontend/lib/features/chat/info/links_screen.dart`: AppBar "Link", body ListView paginated.
- [x] T072 [US4] Sửa `conversation_info_panel.dart`: thêm `InfoSection(title: "Link")` với child `LinkListPreview`. Button "Xem tất cả" enable khi `info.linkCount > 5`.
- [x] T073 [US4] Sửa `router.dart`: thêm `/chat/:id/info/links`.
- [x] T074 [US4] Tap link item → mở URL ở browser/tab mới qua `url_launcher` (`launchUrl(uri, mode: LaunchMode.externalApplication)`). Add dep `url_launcher` vào `pubspec.yaml` nếu chưa có (kiểm tra trước).

**Checkpoint US4**: Section Link render 5 item từ tin TEXT/caption có URL; section File và Media không bị ảnh hưởng; tap link mở browser.

---

## Phase 7: Polish & Cross-Cutting

**Purpose**: Tài liệu, kiểm thử thủ công, cleanup.

- [x] T075 [P] Cập nhật `docs-app-chat/api.md`: thêm section "Conversation Info Panel" với 6 endpoint mới (`/info`, `/media`, `/files`, `/links`, `/pin`, `/mute`) + chú thích sort của `GET /api/conversations`. Reuse format hiện có (table method+path+desc + ví dụ payload).
- [x] T076 [P] Cập nhật `docs-app-chat/roadmap.md`: đánh dấu Feature 013 done, ghi rõ scope ship (5 khối, panel responsive), liên kết tới [spec.md](spec.md).
- [x] T077 [P] Cập nhật `docs-app-chat/data-model.md` (nếu file tồn tại — kiểm tra): bổ sung delta V14/V15.
- [x] T078 Cập nhật `chat_frontend/test/features/chat/info/conversation_info_state_test.dart`: provider test với mock repository (mocktail) cho `conversationInfoProvider`, `pinConversation` invalidate `conversationsProvider`, `muteConversation` cùng vậy.
- [x] T079 Chạy `./mvnw verify` trong `chat-backend/` — tất cả test xanh.
- [x] T080 Chạy `flutter test` trong `chat_frontend/` — tất cả test xanh.
- [x] T081 Chạy `dart format .` và `dart analyze` trong `chat_frontend/` — sạch.
- [x] T082 Smoke test thủ công theo [quickstart.md §4](quickstart.md): chạy backend + frontend với 2 user (alice/bob), verify US1-US4 + edge cases. Đánh dấu pass/fail trong PR description.
- [x] T083 [P] Verify Definition of Done theo CLAUDE.md: không commit `.env`, không log payload pin/mute (`grep -i "log.*pin\\|log.*mute"` trong `chat-backend/src/main/`), test xanh, docs cập nhật.

---

## Dependencies & Execution Order

### Phase dependencies

- **Phase 1 (Setup)**: trống — bỏ qua.
- **Phase 2 (Foundational)**: T001-T009 phải xong trước US1-US4. Trong nội bộ Phase 2:
  - T001 + T002 song song.
  - T003 phụ thuộc T001; T004 phụ thuộc T002.
  - T005, T006, T007, T008, T009 song song (các file độc lập).
- **Phase 3 (US1)**: chạy sau Phase 2. Trong US1 có thể song song theo nhóm BE/FE.
- **Phase 4-6 (US2/US3/US4)**: chạy sau Phase 2. Có thể song song với US1 (nếu đủ người), nhưng cần US1 panel shell để gắn section. Khuyến nghị tuần tự US1 → US2 → US3 → US4.
- **Phase 7 (Polish)**: cuối cùng.

### Story dependencies

- **US1** không phụ thuộc US khác. **MVP** nếu chỉ ship US1.
- **US2/US3/US4** đều cần panel shell từ US1 (T029, T032). Có thể start sớm cho phần backend (endpoint+service), nhưng UI phải đợi T029.

### Within each story

- Backend: Dto → Service → Controller → IT.
- Frontend: Model → Repository → Provider → Widget → Screen → wire vào panel.
- Sau mỗi story: chạy IT/widget test tương ứng để xác nhận checkpoint.

---

## Parallel example — US1 backend setup

```text
# Chạy song song khi Phase 2 đã xong:
T010 — ConversationInfoDtos      (Dto)
T014 — ConversationPreferencesDtos (Dto)
T020 — conversation_info.dart    (FE model)
T021 — conversation_summary.dart (FE model)
T024 — info_header.dart          (FE widget)
T025 — info_section.dart         (FE widget)
T026 — empty_state.dart          (FE widget)
T027 — mute_duration_sheet.dart  (FE widget)
```

8 task trên không đụng file của nhau và không phụ thuộc nhau → song song được.

---

## Implementation Strategy

### MVP — chỉ US1

1. Phase 2 (T001-T009).
2. Phase 3 (T010-T035).
3. Smoke test US1 ở [quickstart.md §4 US1](quickstart.md).
4. **STOP** — ship MVP nếu cần.

### Incremental delivery

1. MVP US1 → demo pin/mute hoạt động.
2. + US2 (Media) → demo gallery.
3. + US3 (File) → demo file list.
4. + US4 (Link) → demo link section.
5. Polish → ship full.

### Parallel team (3 dev)

Sau Phase 2:
- Dev A: US1 (P1 — phức tạp nhất, ưu tiên hàng đầu).
- Dev B: US2 (Media — nặng UI grid).
- Dev C: US3 + US4 (File + Link — tương đồng pattern).

Tất cả gặp nhau ở Phase 7 (docs + smoke test).

---

## Validation

- [x] Mỗi user story có nhánh task riêng + checkpoint độc lập.
- [x] Mỗi endpoint có IT (G7 CLAUDE.md).
- [x] Migration tăng tuần tự V14 → V15.
- [x] Package theo nghiệp vụ (G2): `chat/conversation/{info,media,preferences}/`.
- [x] FE feature module độc lập `features/chat/info/` (G4 hướng phụ thuộc 1 chiều).
- [x] Không over-engineer: UrlExtractor là static utility, không interface (G5).
- [x] Tests có DisplayName tiếng Việt + `@Nested` + AAA (CLAUDE.md "Test backend").
- [x] Mọi task có format `- [ ] Txxx [P?] [USx?] mô tả + path`.

---

## Notes

- [P] = parallelizable (file khác nhau, không phụ thuộc nhau).
- Khuyến cáo commit sau mỗi checkpoint (cuối mỗi phase) để dễ rollback.
- Nếu khi implement phát hiện file/path khác hint trong tasks (vd tên class hiện tại khác), cập nhật task description trước khi tiếp tục.
- Mute/Pin per-user là invariant cốt lõi — verify ở **mọi** IT (FR-035, SC-007).
