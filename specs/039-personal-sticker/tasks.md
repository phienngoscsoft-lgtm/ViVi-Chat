---
description: "Task list — 039 Sticker cá nhân"
---

# Tasks: Sticker cá nhân ("Sticker của tôi")

**Input**: Design documents from `specs/039-personal-sticker/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/personal-stickers-api.yaml](contracts/personal-stickers-api.yaml), [quickstart.md](quickstart.md)

**Tests**: Theo Constitution (Nguyên tắc VI).
- Mỗi endpoint mới có IT happy path + lỗi.
- Luật gửi tin mới có IT.
- Bộ xử lý ảnh / bộ giải mã / khung cắt / chuẩn bị ảnh có unit test.

**Organization**: Theo user story; mỗi phase là một phần tăng dần kiểm được độc lập.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: chạy song song được (file khác nhau, không phụ thuộc task chưa xong)
- **[Story]**: US1–US4 theo spec.md

Đường dẫn:
- Backend gốc `chat-backend/src/main/java/com/example/chat/` (viết tắt `BE/`), test `chat-backend/src/test/java/com/example/chat/` (`BE-T/`).
- Frontend gốc `chat_frontend/lib/` (`FE/`), test `chat_frontend/test/` (`FE-T/`).

---

## Phase 1: Setup (hạ tầng dùng chung)

**Purpose**: Schema + cấu hình mà mọi story cần.

- [X] T001 Viết migration `chat-backend/src/main/resources/db/migration/V80__personal_stickers.sql` theo data-model.md:
  - **`stickers`**: `pack_id` DROP NOT NULL; thêm `owner_user_id` (FK users ON DELETE CASCADE), `image_hash`, `collected_at`, `hidden_at`, `first_sent_at`; 2 CHECK; 3 index (`uq_stickers_owner_image`, `idx_stickers_owner_active`, `idx_stickers_image_hash`).
  - **Bảng mới**: `sticker_images` (CHECK mime ∈ png/jpeg, width/height > 0); `personal_sticker_daily_usage`.
  - **FK**: `stickers.image_hash → sticker_images(hash)`.
  - Comment tiếng Việt giải thích "vì sao".
- [X] T002 [P] Tạo `BE/chat/sticker/personal/PersonalStickerProperties.java`:
  - `@ConfigurationProperties("app.personal-sticker")` record gồm 10 khoá (data-model §4). Compact constructor đặt mặc định khi null hoặc ≤ 0, giống `AppProperties.Attachment`.
  - Thêm khối `app.personal-sticker` có biến môi trường vào `chat-backend/src/main/resources/application.yml`.

---

## Phase 2: Foundational (chặn mọi story)

**⚠️ CRITICAL**: Xong phase này mới bắt đầu US1–US4.

- [X] T003 Tạo `BE/image/BoundedImageDecoder.java` (`@Component`), tách nguyên văn logic từ `BE/avatar/AvatarImageProcessor.java`:
  - `readDimensions(byte[])` → record `ImageDimensions(width, height)`: đọc header, không giải mã.
  - `decode(byte[] bytes, long maxSourcePixels, int minDecodedShortEdge)`: header-first, từ chối vượt trần **trước** khi giải mã, subsampling, áp EXIF.
  - Lỗi ném `InvalidImageException` (mới, cùng gói).
- [X] T004 Sửa `BE/avatar/AvatarImageProcessor.java` dùng `BoundedImageDecoder`; đổi `InvalidImageException` → `InvalidAvatarImageException` ở biên để hành vi/HTTP của avatar giữ nguyên. Chạy `AvatarImageProcessorTest` + `AvatarControllerUserIT` phải xanh (phụ thuộc T003).
- [X] T005 [P] Viết `BE-T/image/BoundedImageDecoderTest.java`: PNG khai 16000×16000 bị từ chối mà không giải mã (đo heap tăng < 50MB); ảnh JPEG EXIF orientation 6 ra đúng chiều; subsampling giữ cạnh ngắn ≥ ngưỡng; bytes rác → `InvalidImageException`.
- [X] T006 Mở rộng `BE/chat/sticker/StickerEntity.java`:
  - Thêm 5 cột mới; `packId` nullable.
  - Factory tĩnh `personal(id, ownerUserId, StickerImageEntity image, Instant now)`.
  - Getter `isPersonal()`, `isHidden()`. Constructor cũ giữ nguyên cho sticker hệ thống.
- [X] T007 [P] Tạo `BE/chat/sticker/personal/StickerImageEntity.java` + `StickerImageRepository.java` (JpaRepository<…, String>; `existsStickerReferencing(hash)` bằng `@Query` trên `stickers`).
- [X] T008 Thêm vào `BE/chat/sticker/StickerRepository.java`, kèm Javadoc "vì sao":
  - `findActivePersonal(ownerId)` (theo `collected_at desc`), `countActivePersonal(ownerId)`, `findPersonalByOwnerAndImage(ownerId, hash)`.
  - `@Modifying` `markPersonalSent(id, senderId)` (COALESCE `first_sent_at`, research R7), `deleteUnsentPersonal(id, ownerId)`, `hidePersonal(id, ownerId)`.
- [X] T009 [P] Tạo `BE/chat/sticker/personal/PersonalStickerLocks.java`: `lockUser(userId)`, `lockImage(hash)` bằng `pg_advisory_xact_lock(hashtextextended(?,0))`, theo mẫu `RefreshTokenRepository`. Javadoc ghi thứ tự khoá người dùng → ảnh.
- [X] T010 [P] Tạo `BE/chat/sticker/personal/PersonalStickerDailyUsageRepository.java` (NamedParameterJdbcTemplate):
  - `usedOn(userId, date)`.
  - `increment(userId, date)`: upsert `ON CONFLICT DO UPDATE used_count = used_count + 1`.
  - `pruneBefore(userId, date)`.
- [X] T011 Sửa `BE/chat/sticker/StickerDtos.java` (`StickerRef` thêm `boolean personal`) và `BE/chat/sticker/StickerService.java` (`toRef` điền `personal`). Cập nhật `BE-T/chat/sticker/StickerServiceTest.java` + `StickerControllerIT.java`: assert `personal=false` cho sticker hệ thống.
- [X] T012 [P] Sửa `FE/data/models/sticker.dart`: thêm `final bool personal` (JSON thiếu → false; toJson có). Cập nhật test model sticker hiện có nếu so sánh JSON.
- [X] T013 [P] Tạo `FE/data/models/personal_sticker_collection.dart`:
  - `PersonalStickerQuota { maxActive, activeCount, dailyLimit, usedToday }`, có getter `isFull`, `isDailyLimitReached`.
  - `PersonalStickerCollection { items, quota }` + `fromJson`.
  - `PersonalStickerSaveResult { sticker, alreadyInCollection, quota }`.
- [X] T014 Tạo `FE/data/personal_sticker_repository.dart` (+ `personalStickerRepositoryProvider`) qua `ApiClient`:
  - `listMine()`, `create(Uint8List bytes, String fileName)` dùng `postMultipart('/api/stickers/mine', …, fileField: 'file')`.
  - `saveFromMessage(messageId)`, `delete(stickerId)`.

**Checkpoint**: Migration chạy được, avatar vẫn xanh, model và repository sẵn sàng.

---

## Phase 3: User Story 1 — Tạo sticker từ ảnh trong máy và gửi (Priority: P1) 🎯 MVP

**Goal**: Người dùng tạo sticker từ ảnh trong máy, thấy nó trong "Của tôi" trên mọi máy, gửi được trong 1:1 và nhóm như sticker hệ thống.

**Independent Test**: Quickstart US1 bước 1–7. Tự động: `PersonalStickerControllerIT` nhóm "Tạo" + "Danh sách", `PersonalStickerSendIT`.

### Tests cho US1

- [X] T015 [P] [US1] Viết `BE-T/chat/sticker/personal/StickerImageProcessorTest.java` (`@Nested`, `@DisplayName` tiếng Việt, `// FR-xxx`):
  - PNG có alpha → PNG giữ trong suốt; JPEG → JPEG RGB.
  - 2000×1000 → 512×256; 300×200 giữ nguyên (không phóng to).
  - WebP vào → PNG/JPEG ra; EXIF xoay → đúng chiều; metadata bị xoá.
  - Cạnh 5000 → `STICKER_IMAGE_TOO_LARGE` (không giải mã); tỉ lệ 5:1 → `STICKER_BAD_ASPECT_RATIO`; PDF → `STICKER_UNSUPPORTED_FORMAT`.
  - Ảnh nhiễu PNG vượt 500KB → tự giảm cạnh tới ≤ 500KB.
  - Cùng input → cùng hash.
- [X] T016 [P] [US1] Viết `BE-T/chat/sticker/personal/PersonalStickerControllerIT.java` nhóm `@Nested` "POST /api/stickers/mine" và "GET /api/stickers/mine" (`@MockBean StorageClient`, dọn `stickers` / `sticker_images` / `personal_sticker_daily_usage` trước và sau mỗi test):
  - Tạo hợp lệ → 200, quota tăng, storage.upload 1 lần với khoá `sticker/personal/<hash>.jpg`.
  - Tạo lại cùng ảnh → 200 `alreadyInCollection=true`, không tăng `usedToday`, upload không gọi thêm.
  - Hai người cùng ảnh → 2 sticker, 1 dòng `sticker_images`, upload 1 lần.
  - Thiếu JWT → 401.
  - File 6MB → 413 `STICKER_FILE_TOO_LARGE`.
  - GET trả mới nhất trước, không chứa sticker của người khác.
  - `GET /api/stickers/packs` không bao giờ chứa sticker cá nhân (FR-001).
- [X] T017 [P] [US1] Viết `BE-T/chat/sticker/personal/PersonalStickerSendIT.java`:
  - Chủ gửi qua DM + room → 200, payload `sticker.personal=true`, `first_sent_at` được đặt.
  - Người khác gửi bằng id đó → 403 `PERSONAL_STICKER_NOT_OWNED`.
  - Người khác **chuyển tiếp** tin chứa sticker đó → 200 (FR-030).
  - Lịch sử DM trả `sticker` đầy đủ cho người nhận.
- [X] T018 [P] [US1] Viết `FE-T/features/chat/sticker/personal/sticker_crop_rect_test.dart`:
  - Khung mặc định là vùng lớn nhất ở giữa, tỉ lệ ≤ 4:1 (ảnh 1080×8000 → 1080×4320).
  - `moveBy` kẹp trong ảnh; `resizeCorner` giữ ≤ 4:1 và kích thước tối thiểu.
- [X] T019 [P] [US1] Viết `FE-T/features/chat/sticker/personal/sticker_image_preparation_test.dart` cho hàm thuần `buildStickerBytes(rgba, srcW, srcH, cropRect)`:
  - Có alpha → PNG; không → JPEG; cạnh dài ≤ 512; ảnh nhỏ không phóng to.
- [X] T020 [P] [US1] Viết `FE-T/data/personal_sticker_repository_test.dart` (mocktail `ApiClient`): parse list/quota, `personal=true`, create gửi multipart đúng field.

### Implementation cho US1 — Backend

- [X] T021 [P] [US1] Tạo `BE/chat/sticker/personal/ProcessedStickerImage.java` (record bytes, mime, width, height, sha256Hex, fileExtension) và `BE/chat/sticker/personal/StickerImageProcessor.java` theo research R3. Dùng `BoundedImageDecoder` + Tika + Thumbnailator + ImageIO; tham số từ `PersonalStickerProperties`. Mỗi bước là một hàm riêng ≤ 30 dòng.
- [X] T022 [P] [US1] Tạo `BE/chat/sticker/personal/StickerProcessingGate.java`: `Semaphore(maxConcurrentProcessing, true)`; `<T> T runExclusive(Supplier<T>)`. `tryAcquire(processingWaitTimeout)` thất bại → `ApiException(503, "STICKER_PROCESSING_BUSY", …)`; giải phóng trong `finally`.
- [X] T023 [US1] Tạo `BE/chat/sticker/personal/PersonalStickerDtos.java` (Quota, ListResponse, SaveResponse, SaveFromMessageRequest) và `BE/chat/sticker/personal/PersonalStickerService.java` với `listMine(userId)` và `createFromUpload(userId, bytes)`:
  1. Kiểm trước không khoá (đầy / hết lượt → lỗi sớm).
  2. `gate.runExclusive(processor::process)`.
  3. `TransactionTemplate`:
     - `locks.lockUser` → sticker cùng (owner, hash) đang có → trả `alreadyInCollection`.
     - Kiểm lại trần 100 + lượt 30 trong khoá.
     - `locks.lockImage` → chưa có `sticker_images` thì insert + `storage.upload`.
     - Insert sticker hoặc khôi phục sticker ẩn (`collected_at=now`, `hidden_at=null`).
     - `pruneBefore` + `increment`.

   Ngày tính bằng `ZoneId.of(quotaZone)`. Lỗi giới hạn: 409 `STICKER_COLLECTION_FULL`, 429 `STICKER_DAILY_LIMIT`.
- [X] T024 [US1] Tạo `BE/chat/sticker/personal/PersonalStickerController.java`:
  - `GET /api/stickers/mine`.
  - `POST /api/stickers/mine` (multipart `file`). Kiểm `file.getSize() > maxUploadBytes` → 413 **trước** khi đọc bytes.
  - Lấy userId từ `AuthFilter.USER_ID_ATTR` như `AvatarController`. Không chứa logic nghiệp vụ.
- [X] T025 [US1] Sửa `BE/chat/sticker/StickerService.java`: `findStickerForSend(stickerId, senderId)` thêm nhánh cá nhân theo research R8:
  1. `markPersonalSent` trả 1 → hợp lệ.
  2. Trả 0 → tra lại: không phải chủ → 403 `PERSONAL_STICKER_NOT_OWNED`; đã ẩn → 400 `STICKER_DELETED`.

  Sửa lời gọi ở `BE/chat/message/MessageService.java` (persist, truyền `senderId`). Cập nhật `StickerServiceTest` theo chữ ký mới.

### Implementation cho US1 — Frontend

- [X] T026 [P] [US1] Tạo `FE/features/chat/sticker/personal/sticker_crop_rect.dart`: lớp bất biến `StickerCropRect`.
  - Hằng số có tên: `maxAspectRatio = 4.0`, `minSidePx`.
  - Hàm: `initialFor(imageW, imageH)`, `moveBy(dx, dy, bounds)`, `resizeCorner(corner, dx, dy, bounds)`.
- [X] T027 [P] [US1] Tạo `FE/features/chat/sticker/personal/sticker_image_preparation.dart`:
  - Hằng số: `maxSourcePixels = 100000000`, `previewMaxEdge = 2048`, `outputMaxEdge = 512`, `jpegQuality = 90`.
  - `decodeStickerSource(Uint8List)`: `ui.ImmutableBuffer` + `ImageDescriptor`, từ chối > 100MP bằng `StickerSourceTooLargeException`, `instantiateCodec` với target ≤ 2048 → `StickerSource { ui.Image preview }`.
  - `prepareStickerUpload(StickerSource, StickerCropRect)`: `toByteData(rawStraightRgba)` → `compute(buildStickerBytes, …)` → `PreparedSticker`.
  - `buildStickerBytes` là hàm top-level thuần (package `image`: `copyCrop`, `copyResize` average, `encodePng` / `encodeJpg`).
- [X] T028 [US1] Tạo `FE/features/chat/sticker/personal/sticker_crop_view.dart`: hiện ảnh xem trước (`RawImage`) với khung `StickerCropRect`, 4 núm góc + kéo thân, nền mờ ngoài khung. Toạ độ màn hình ↔ ảnh qua `FittedSizes`. Con trỏ chuột theo quy ước `SafeHoverRegion` / clickable của repo.
- [X] T029 [US1] Tạo `FE/features/chat/sticker/personal/sticker_crop_dialog.dart`:
  - `showStickerCropDialog(context, StickerSource) → Future<PreparedSticker?>`.
  - Giao diện: mobile toàn màn hình, desktop/web hộp thoại.
  - Nút "Huỷ" / "Tạo"; trạng thái đang xử lý; lỗi qua `showErrorToast`.
- [X] T030 [US1] Tạo `FE/features/chat/sticker/personal/personal_sticker_errors.dart`: `personalStickerErrorMessage(Object error)` ánh xạ mã ở research R13 → l10n; còn lại → `friendlyErrorMessage`.
- [X] T031 [US1] Tạo `FE/features/chat/sticker/personal/personal_sticker_collection_notifier.dart`:
  - `AsyncNotifier<PersonalStickerCollection>`, `ref.watch(currentAccountIdProvider)` để đổi tài khoản thì làm mới.
  - Hàm: `refresh()`, `applySaveResult(result)` (đưa lên đầu, cập nhật quota), `removeLocally(id)`.
- [X] T032 [US1] Tạo `FE/features/chat/sticker/personal/personal_sticker_flows.dart` với `createPersonalStickerFromDevice(BuildContext, WidgetRef)`:
  1. Kiểm quota (đầy / hết lượt → `AppToast` **trước** khi mở bộ chọn, FR-022).
  2. `ImagePicker().pickImage(source: gallery, maxWidth: 2048, maxHeight: 2048)` → `decodeStickerSource` → `showStickerCropDialog` → `repository.create`.
  3. `applySaveResult` → toast thành công hoặc "đã có". Lỗi → `personalStickerErrorMessage`.
- [X] T033 [US1] Tạo `FE/features/chat/sticker/personal/personal_sticker_grid.dart`:
  - Lưới dùng cùng `maxCrossAxisExtent` / `memCacheWidth` với picker. Ô đầu là "+".
  - Trạng thái rỗng (lời mời + nút "+"), loading, lỗi + thử lại. Bấm ô → `onPickSticker`.
- [X] T034 [US1] Sửa `FE/features/chat/widgets/unified_composer_picker.dart`:
  - Thêm `_mineIndex = -2`; khi mở picker gọi `personalStickerCollectionProvider.notifier.refresh()`.
  - Desktop: icon "Của tôi" sau "Gần đây" trong `_buildStickerTabBar`; nút "+" gọi `createPersonalStickerFromDevice`.
  - Mobile: item "Của tôi" sau "Gần đây" trong `_mobileTabItems`; `onOpenStore` gọi luồng tạo.
  - `_buildStickerBody` ủy quyền cho `PersonalStickerGrid` khi `_mineIndex`.
  - `_recentStickers()` thêm sticker "Của tôi" vào bảng tra id (FR-032).
- [X] T035 [US1] Thêm chuỗi vi + en vào `FE/l10n/app_vi.arb`, `FE/l10n/app_en.arb`:
  - Nhãn "Của tôi", lời mời rỗng, "Tạo", "Huỷ", đang xử lý, tạo thành công, đã có.
  - Đủ 9 thông báo lỗi R13, "ảnh quá lớn (100MP)".

  Chạy `flutter gen-l10n`.
- [X] T036 [US1] Sửa `FE/features/chat/outbox/send_failure_classifier.dart`: mã `STICKER_DELETED`, `PERSONAL_STICKER_NOT_OWNED` → lỗi vĩnh viễn với chuỗi l10n. Thêm case vào test classifier hiện có (`FE-T/features/chat/outbox/send_failure_classifier_test.dart` nếu có, không thì tạo).

**Checkpoint**: US1 chạy độc lập là MVP: tạo, xem, gửi sticker cá nhân.

---

## Phase 4: User Story 2 — Lưu ảnh / sticker trong cuộc trò chuyện (Priority: P2)

**Goal**: "Lưu thành sticker" từ tin sticker cá nhân (dùng chung ảnh) và từ tin ảnh (qua bước cắt).

**Independent Test**: Quickstart US2 bước 1–4. Tự động: `PersonalStickerControllerIT` nhóm "POST /api/stickers/mine/from-message".

- [X] T037 [P] [US2] Thêm nhóm `@Nested` "POST /api/stickers/mine/from-message" vào `BE-T/chat/sticker/personal/PersonalStickerControllerIT.java`:
  - Thành viên lưu sticker cá nhân của người khác → 200, cùng `image_hash`, upload không gọi.
  - Lưu lần 2 → `alreadyInCollection`, không trừ lượt.
  - Không phải thành viên → 404.
  - Tin đã thu hồi → 404.
  - Tin "xoá ở phía tôi" → 404.
  - Tin sticker hệ thống → 400 `NOT_PERSONAL_STICKER`.
  - Tin văn bản → 400 `NOT_PERSONAL_STICKER`.
  - Lưu lại sticker mình đã ẩn → khôi phục, trừ 1 lượt.
- [X] T038 [US2] Thêm `saveFromMessage(userId, messageId)` vào `BE/chat/sticker/personal/PersonalStickerService.java`:
  - Kiểm quyền xem: `messageRepo.jdbcFindById`, thành viên qua `ConversationMemberRepository`, `RoomHistoryVisibility.visibleFromIncludingClearedHistory`, `!isRecalled`, `!UserMessageHiddenRepository.existsByUserIdAndMessageId`. Mọi vi phạm → 404 cùng message.
  - Nguồn phải là sticker cá nhân.
  - Gom phần "gắn ảnh vào bộ sưu tập dưới khoá + kiểm giới hạn + trừ lượt" thành hàm private dùng chung với `createFromUpload`.

  Thêm endpoint `POST /api/stickers/mine/from-message` (`@Valid SaveFromMessageRequest`) vào `PersonalStickerController.java`.
- [X] T039 [P] [US2] Sửa `FE/features/chat/widgets/copy_image_action.dart`: đổi `_imageBytesOf` thành hàm public `attachmentImageBytes(ProviderContainer, Attachment)`, giữ nguyên hành vi copy ảnh.
- [X] T040 [US2] Thêm vào `FE/features/chat/sticker/personal/personal_sticker_flows.dart`:
  - `savePersonalStickerFromMessage(context, ref, ChatMessage)` → `repository.saveFromMessage` → toast thành công / đã có / lỗi.
  - `createPersonalStickerFromImageMessage(context, ref, ChatMessage)`: kiểm quota trước → `attachmentImageBytes` → cùng chuỗi decode / cắt / tạo của T032. Tách phần chung thành hàm private, không chép.
- [X] T041 [US2] Sửa `FE/features/chat/widgets/message_action_item.dart` (enum `saveAsSticker`) và `FE/features/chat/widgets/message_context_menu.dart`:
  - Điều kiện `canSaveAsSticker` = (!isRecalled && ảnh không phải GIF) || (`sticker?.personal == true` && !isRecalled).
  - Thêm mục cho cả danh sách desktop (nhóm 2) lẫn lưới mobile.
  - Xử lý trong `handle` gọi T040 theo loại tin. Thêm chuỗi l10n "Lưu thành sticker".
- [X] T042 [P] [US2] Viết widget test `FE-T/features/chat/widgets/message_context_menu_save_sticker_test.dart`:
  - Tin ảnh JPG và tin sticker cá nhân có mục "Lưu thành sticker".
  - Sticker hệ thống, GIF, video, tin thu hồi không có.

**Checkpoint**: US1 + US2 chạy độc lập.

---

## Phase 5: User Story 3 — Xoá sticker mà tin cũ vẫn còn (Priority: P2)

**Goal**: Xoá khỏi "Của tôi". Đã gửi thì chỉ ẩn; chưa gửi thì xoá hẳn file nếu không ai dùng chung.

**Independent Test**: Quickstart US3 bước 1–4. Tự động: `PersonalStickerControllerIT` nhóm "DELETE".

- [X] T043 [P] [US3] Thêm nhóm `@Nested` "DELETE /api/stickers/mine/{id}" vào `BE-T/chat/sticker/personal/PersonalStickerControllerIT.java`:
  - Sticker đã gửi → 204, `hidden_at` có, tin cũ (GET lịch sử) vẫn trả `sticker` đủ url.
  - Chưa gửi, không ai dùng chung → 204, dòng + `sticker_images` biến mất, `storage.delete` gọi đúng khoá.
  - Chưa gửi nhưng người khác dùng chung ảnh → dòng mình biến mất, `sticker_images` còn, `storage.delete` không gọi.
  - Xoá sticker người khác → 404.
  - Xoá lại lần 2 → 204 (idempotent).
  - Sau khi xoá, chủ gửi → 400 `STICKER_DELETED`.
  - Xoá khi đủ 100 → tạo thêm được.
- [X] T044 [US3] Thêm `deleteFromCollection(userId, stickerId)` vào `BE/chat/sticker/personal/PersonalStickerService.java` theo research R7:
  1. `lockUser`.
  2. `deleteUnsentPersonal` trả 1 → `lockImage` → không còn sticker trỏ tới → `storage.delete(objectKey)` rồi xoá `sticker_images`, cả hai trước commit.
  3. Trả 0 → `hidePersonal`. Cũng 0 → kiểm đã ẩn của chính mình → 204, ngược lại → 404.

  Thêm `DELETE /api/stickers/mine/{stickerId}` vào controller (204).
- [X] T045 [US3] Sửa `FE/features/chat/sticker/personal/personal_sticker_grid.dart`:
  - Ô sticker có nhấn giữ (mobile) và chuột phải (desktop) mở mục "Xoá khỏi Sticker của tôi" → hộp xác nhận → `repository.delete` → `removeLocally` + toast.
  - Lỗi → `personalStickerErrorMessage`. Thêm chuỗi l10n vi/en.
- [X] T046 [P] [US3] Viết `FE-T/features/chat/sticker/personal/personal_sticker_grid_test.dart`:
  - Trạng thái rỗng hiện lời mời + "+".
  - Có sticker → ô "+" đứng đầu.
  - Chuột phải → menu xoá → xác nhận → gọi repository.delete và ô biến mất.
- [X] T047 [P] [US3] Viết `FE-T/features/chat/sticker/personal/personal_sticker_collection_notifier_test.dart`:
  - `applySaveResult` đưa lên đầu, không nhân đôi khi đã có.
  - `removeLocally` cập nhật `activeCount`.
  - Đổi `currentAccountIdProvider` → tải lại.

**Checkpoint**: US1–US3 chạy độc lập.

---

## Phase 6: User Story 4 — Giới hạn rõ ràng, máy chủ không quá tải (Priority: P3)

**Goal**: Kiểm chứng và hoàn thiện các lớp bảo vệ: trần 100/30 khi đồng thời, bom ảnh, hàng chờ xử lý, thông báo trước khi chọn ảnh.

**Independent Test**: Quickstart US4 bước 1–4 (đặt giới hạn nhỏ qua biến môi trường). Tự động: các test dưới đây.

- [X] T048 [P] [US4] Thêm nhóm `@Nested` "Giới hạn" vào `BE-T/chat/sticker/personal/PersonalStickerControllerIT.java` (`@TestPropertySource` hạ trần: max-active=3, daily-limit=4):
  - Đủ 3 → 409 `STICKER_COLLECTION_FULL`; lượt thứ 5 → 429 `STICKER_DAILY_LIMIT`.
  - 10 luồng tạo đồng thời (ExecutorService + CountDownLatch, ảnh khác nhau) → tổng sticker ≤ 3 và `used_count` ≤ 4 (SC-009).
  - Dòng lượt của ngày hôm trước bị dọn khi tạo hôm nay.
  - Ảnh bom 16000×16000 → 400 `STICKER_IMAGE_TOO_LARGE`; PDF → 400 `STICKER_UNSUPPORTED_FORMAT`.
- [X] T049 [P] [US4] Viết `BE-T/chat/sticker/personal/StickerProcessingGateTest.java`:
  - 2 tác vụ chạy song song được; tác vụ thứ 3 chờ rồi chạy khi có chỗ.
  - Hết `processing-wait-timeout` (đặt 100ms) → `ApiException` 503 `STICKER_PROCESSING_BUSY`.
  - Tác vụ ném lỗi vẫn trả lại quyền.
- [X] T050 [US4] Rà `BE/chat/sticker/personal/PersonalStickerService.java`: lỗi 503 hoặc lỗi xử lý ảnh xảy ra **trước** transaction nên không trừ lượt. Ném lỗi trong transaction (vd upload kho lỗi) → rollback, không trừ lượt. Bổ sung test vào T048 nếu thiếu nhánh: `StorageClient.upload` ném lỗi → 5xx, `usedToday` không đổi.
- [X] T051 [US4] Kiểm FR-022 phía ứng dụng trong `FE/features/chat/sticker/personal/personal_sticker_flows.dart`:
  - Cả 3 luồng (máy, tin ảnh, tin sticker) kiểm `quota.isFull` / `isDailyLimitReached` trước khi mở bộ chọn ảnh hoặc bước cắt.
  - Ảnh > 100MP báo "Ảnh quá lớn" ngay trên máy.
  - Thêm test cho hàm kiểm trước vào `FE-T/features/chat/sticker/personal/personal_sticker_collection_notifier_test.dart` hoặc file test luồng riêng.

**Checkpoint**: Mọi user story hoàn chỉnh.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T052 [P] Cập nhật `docs-app-chat/api.md`: 4 endpoint (3 mới + luật gửi), bảng mã lỗi R13. Cập nhật `docs-app-chat/data-model.md`: bảng `sticker_images`, `personal_sticker_daily_usage`, cột mới của `stickers`.
- [X] T053 [P] Thêm nhóm biến `APP_PERSONAL_STICKER_*` (giá trị mặc định, comment) vào `.env.example` và `.env.prod.example`.
- [X] T054 Chạy `cd chat-backend && ./mvnw test -Dtest='*Sticker*,*Avatar*,BoundedImageDecoderTest,*Forward*,DmControllerIT,RoomMessage*'`, sau đó `./mvnw verify`. Đọc surefire nếu đỏ; DB test dùng chung, lần chạy bị kill có thể làm đỏ giả.
- [X] T055 Chạy `cd chat_frontend && dart format . && flutter analyze && flutter test`. So danh sách test đỏ theo tên với baseline đã biết (memory: test FE đỏ sẵn), không được thêm đỏ mới.
- [X] T056 Cập nhật memory `project_039-personal-sticker-status.md`: trạng thái, bẫy gặp khi làm, việc còn lại (smoke tay theo quickstart.md).
- [ ] T057 Kiểm thủ công theo [quickstart.md](quickstart.md) (US1–US4 + sao lưu). Việc này do người dùng làm hoặc chạy qua dev server/simulator khi có thể.
  - Đã thử 2026-10-01 trên bản web (1280px) + backend dev + MinIO thật: lưu từ tin sticker (dùng chung ảnh, không tải thêm), lưu từ tin ảnh qua bước cắt, gửi từ "Của tôi", xoá sticker chưa gửi (mất dòng + object), xoá sticker đã gửi (chỉ ẩn, tin cũ còn sau tải lại), người khác gửi → 403, ảnh public tải được không cần đăng nhập.
  - Còn lại: iOS / Android / macOS / Windows (bộ chọn ảnh native, HEIC, ảnh chụp dọc có EXIF), biến thể mobile, thử giới hạn với `APP_PERSONAL_STICKER_MAX_ACTIVE=3`, và bước sao lưu.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (P1)**: không phụ thuộc.
- **Foundational (P2)**: cần T001–T002. T004 cần T003. T008 cần T006. T011 cần T006. T014 cần T012–T013.
- **US1 (P3)**: cần Foundational xong.
- **US2 (P4)**: cần US1 (service `createFromUpload` để tách hàm chung; luồng cắt ảnh FE).
- **US3 (P5)**: cần US1 (đã có sticker để xoá). Độc lập với US2.
- **US4 (P6)**: cần US1 (đường tạo). Nhánh "lưu từ tin" trong T051 cần US2.
- **Polish (P7)**: sau mọi story.

### Trong từng story

- Test viết trước, chạy thấy đỏ, rồi mới cài đặt.
- Backend: processor/gate → service → controller → luật gửi.
- Frontend: thuần (rect, preparation) → widget (crop view/dialog) → notifier → flow → picker / menu.

### Parallel Opportunities

- Phase 1: T002 song song với T001.
- Phase 2: T005, T007, T009, T010, T012, T013 song song sau khi T003/T006 xong theo từng nhánh.
- US1: T015–T020 (test) song song; T021, T022, T026, T027 song song (4 file độc lập, 2 phía).
- US2 và US3 có thể làm song song bởi hai người sau US1 (khác endpoint, khác vùng UI: menu tin vs lưới).

## Parallel Example: User Story 1

```text
# Test (song song):
T015 StickerImageProcessorTest   T016 PersonalStickerControllerIT (Tạo/Danh sách)
T017 PersonalStickerSendIT       T018 sticker_crop_rect_test
T019 sticker_image_preparation_test   T020 personal_sticker_repository_test

# Lõi (song song):
T021 StickerImageProcessor (BE)  T022 StickerProcessingGate (BE)
T026 StickerCropRect (FE)        T027 sticker_image_preparation (FE)
```

## Implementation Strategy

### MVP First (User Story 1)

1. Phase 1 + 2 → nền.
2. Phase 3 (US1) → **dừng, kiểm** quickstart US1: tạo + gửi được là đã có giá trị cho người dùng.
3. Phase 4–6 lần lượt; mỗi phase kiểm độc lập trước khi đi tiếp.

### Incremental Delivery

- US1 → tính năng dùng được.
- US2 → sticker lan truyền kiểu Zalo.
- US3 → không kẹt trần 100.
- US4 → chứng minh bảo vệ máy chủ.

Mỗi bước không phá bước trước: luật gửi và `StickerRef.personal` tương thích ngược với ứng dụng cũ.
