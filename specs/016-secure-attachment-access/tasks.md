# Tasks: Secure Attachment Access — Khoá quyền truy cập file đính kèm & dọn file mồ côi

**Input**: Design documents from `/specs/016-secure-attachment-access/`
**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/attachment-api.yaml, quickstart.md

**Tests**: CÓ — CLAUDE.md bắt buộc integration test cho mọi endpoint công khai (Definition of Done); test đặt tên theo quy ước `@DisplayName` tiếng Việt + `@Nested`.

**Organization**: Task nhóm theo user story trong spec.md để từng story triển khai & test độc lập.

## Phase 1: Setup (hạ tầng cấu hình & storage client)

- [x] T001 Thêm config mới vào `chat-backend/src/main/resources/application.yml`: `app.storage.download-url-ttl-minutes` (default 15, env `APP_STORAGE_DOWNLOAD_URL_TTL_MINUTES`), `app.attachment.orphan-hours` (default 24, env `APP_ATTACHMENT_ORPHAN_HOURS`), `app.attachment.gc-cron` (default `0 30 2 * * *`, env `APP_ATTACHMENT_GC_CRON`); mở rộng record `Storage` + thêm record `Attachment` trong `chat-backend/src/main/java/com/example/chat/config/AppProperties.java`
- [x] T002 [P] Mở rộng interface `chat-backend/src/main/java/com/example/chat/chat/attachment/StorageClient.java` thêm 3 method: `presignGet(objectKey, ttl)`, `headObjectSize(objectKey)` (trả Optional<Long>), `readFirstBytes(objectKey, n)`; implement trong `MinioStorageClient.java` bằng `S3Presigner.presignGetObject`, `s3.headObject`, `s3.getObject` với range `bytes=0-16383`
- [x] T003 [P] Sửa `docker-compose.dev.yml` service `minio-init`: thay `mc anonymous set download local/chat-attachments` bằng `mc anonymous set none local/chat-attachments` (bucket `avatars` GIỮ NGUYÊN download); cập nhật `.env.example` với 3 biến env mới của T001

## Phase 2: Foundational (bảng attachments + vòng đời cơ bản — chặn mọi user story)

- [x] T004 Tạo migration `chat-backend/src/main/resources/db/migration/V40__create_attachments.sql`: bảng `attachments` theo data-model.md (id UUID PK, uploader_id FK users, object_key UNIQUE, mime, size_bytes, name, width, height, duration_ms, status, verified, created_at, attached_at) + index `idx_attachments_status_created` + cột `messages.attachment_id UUID NULL` FK + partial index `idx_messages_attachment_id`
- [x] T005 Tạo `chat-backend/src/main/java/com/example/chat/chat/attachment/AttachmentEntity.java` (JPA, enum trạng thái `AttachmentStatus {PENDING, ATTACHED, DELETED}`) và `AttachmentRepository.java` (Spring Data JPA; query: `findByIdAndUploaderId`, `findAllByStatusAndCreatedAtBefore`, `countLiveMessagesReferencing(attachmentId)` — native query đếm messages sống trỏ tới attachment)
- [x] T006 Tạo `chat-backend/src/main/java/com/example/chat/chat/attachment/AttachmentUrlSigner.java`: component bọc `StorageClient.presignGet` + TTL từ `AppProperties`, trả record `SignedUrl(url, expiresAt)`; KHÔNG log URL đã ký
- [x] T007 Sửa `AttachmentService.upload()` (multipart): sau khi upload MinIO, insert row `attachments` status=PENDING, verified=true (đã Tika lúc upload); response dùng id của row. Sửa `getPresignedUrl()`: insert row PENDING, verified=false với metadata khai báo; cập nhật `AttachmentDtos.java` — `UploadResponse` thêm `urlExpiresAt`, response `url` là presigned GET từ T006
- [x] T008 Unit test `chat-backend/src/test/java/com/example/chat/chat/attachment/AttachmentUrlSignerTest.java`: TTL đúng config, URL chứa object key, expiresAt = now + TTL (@DisplayName tiếng Việt, pattern should..._when...)

**Checkpoint**: `mvn test` xanh — bảng + row lifecycle sẵn sàng cho mọi story

## Phase 3: User Story 1 — Chỉ thành viên hội thoại tải được file (P1) 🎯 MVP

**Goal**: Khoá bucket xong, mọi link tải là presigned ngắn hạn đính sẵn trong payload; endpoint refresh có kiểm tra membership; FE tự refresh.

**Independent Test**: Member mở ảnh/tải file OK; non-member gọi refresh → 403; truy cập MinIO không chữ ký → từ chối; link quá TTL → vô hiệu.

- [x] T009 [US1] Sửa `DmService.send` + `RoomMessageService.send` (`chat-backend/src/main/java/com/example/chat/chat/{dm/DmService.java,room/RoomMessageService.java}`): request attachment đổi từ URL-based sang `attachmentId` (cập nhật `DmDtos`/`RoomMessageController` DTO); attach = load row (phải thuộc uploader, chưa DELETED) → set `messages.attachment_id` + status=ATTACHED + attached_at cùng transaction (verify nội dung presign để Phase 5/US3 — tạm chỉ attach khi `verified=true`, row chưa verified trả 400 `ATTACHMENT_NOT_VERIFIED` placeholder sẽ nới ở US3); bỏ logic verify URL prefix cũ
- [x] T010 [US1] Sửa `MessagePayload.of()` trong `chat-backend/src/main/java/com/example/chat/chat/dm/DmDtos.java`: attachment payload thêm `id`, `urlExpiresAt`, field `url` = presigned GET ký qua `AttachmentUrlSigner`; cập nhật toàn bộ call site (DmService, RoomMessageService, PinService, BookmarkService, ForwardService, ConversationMediaService, MessageSearchService, RecallService…) truyền signer/attachment context; đảm bảo message không đính kèm không đổi payload
- [x] T011 [US1] Thêm endpoint `GET /api/attachments/{id}/url` trong `AttachmentController.java` + method `refreshUrl(attachmentId, userId)` trong `AttachmentService.java`: kiểm tra tồn tại message sống (không recall/hard-delete/hide-for-user) tham chiếu attachment trong conversation mà user là thành viên hiện tại (query trong `AttachmentRepository`); vi phạm → 403/404 + log WARN (userId + attachmentId, không log URL); `@RateLimit(USER, 120/60s)`
- [x] T012 [US1] Integration test `chat-backend/src/test/java/com/example/chat/chat/attachment/AttachmentAccessControlIT.java` (@SpringBootTest + Testcontainers, @Nested theo nhánh): member DM → 200 + url; member room → 200; non-member → 403; message đã recall → 403; attachment DELETED → 404; thành viên đã rời nhóm → 403; payload history có `attachment.id/url/urlExpiresAt` // FR-002, FR-005, FR-006, FR-016
- [x] T013 [P] [US1] Sửa `chat_frontend/lib/data/models/attachment.dart` (thêm `id`, `urlExpiresAt`, parse từ payload mới) và `chat_frontend/lib/data/attachment_repository.dart` (upload/presign đọc response mới; thêm `Future<Attachment> refreshUrl(String id)` gọi `GET /api/attachments/{id}/url`, dedupe in-flight theo id)
- [x] T014 [US1] Sửa `chat_frontend/lib/features/chat/widgets/message_bubble_image.dart`: `CachedNetworkImage(cacheKey: attachment.id)`; nếu `urlExpiresAt` đã qua → refresh trước khi render; errorWidget → refresh 1 lần rồi rebuild; sửa `message_bubble_file.dart` + `MediaViewer`: tap mở/tải luôn xin link mới qua `refreshUrl` trước `launchUrl`
- [x] T015 [P] [US1] Widget test `chat_frontend/test/features/chat/widgets/message_bubble_image_refresh_test.dart` (mocktail): url hết hạn → gọi refreshUrl rồi render ảnh; refresh lỗi → hiện placeholder lỗi; url còn hạn → không gọi refresh

**Checkpoint**: US1 chạy end-to-end với tin nhắn MỚI — MVP bảo mật đạt được

## Phase 4: User Story 2 — Ảnh/file cũ vẫn xem được sau khi siết quyền (P1)

**Goal**: Backfill một lần để tin cũ đi chung luồng cấp link mới.

**Independent Test**: DB seed tin nhắn kiểu cũ (attachment_url, chưa có attachment_id) → sau migration, history/gallery trả payload có link ký; đếm message chưa match = 0.

- [x] T016 [US2] Tạo migration `chat-backend/src/main/resources/db/migration/V41__backfill_attachments.sql` theo data-model.md: insert DISTINCT attachment_url → row ATTACHED verified=true (strip prefix base-url bằng regexp), update `messages.attachment_id`; idempotent (WHERE attachment_id IS NULL)
- [x] T017 [US2] Integration test `chat-backend/src/test/java/com/example/chat/chat/attachment/AttachmentBackfillIT.java`: seed message với attachment_url kiểu cũ qua SQL (trước khi gọi API), chạy logic backfill (gọi lại SQL V41 dạng idempotent), assert: history DM trả attachment.id + url ký; 2 message forward cùng url → cùng attachment_id; message có url không khớp prefix → không crash, được log // FR-012, SC-006
- [x] T018 [US2] Thêm hướng dẫn vận hành trong `specs/016-secure-attachment-access/quickstart.md` đã có + cập nhật `docs-app-chat/setup.md`: bước `mc anonymous set none local/chat-attachments` cho môi trường đang chạy + query kiểm tra sau backfill `count(*) ... attachment_id IS NULL`

**Checkpoint**: dữ liệu cũ + mới cùng một luồng — có thể khoá bucket production an toàn

## Phase 5: User Story 3 — Kiểm chứng nội dung upload presign trước khi gắn (P2)

**Goal**: File presign phải đúng nội dung khai báo mới gắn được vào tin nhắn.

**Independent Test**: Presign khai PDF, PUT nội dung khác → gửi tin 400 INVALID_MIME + object bị xoá; hợp lệ → gửi OK.

- [x] T019 [US3] Thêm `verifyAndAttach(attachmentId, senderId)` trong `AttachmentService.java`: nếu `verified=false` → `headObjectSize` so limit theo kind (mime thật quyết định kind), `readFirstBytes(16KB)` + Tika detect so allowlist; fail → `storage.delete(objectKey)` + status=DELETED + throw `ApiException` (INVALID_MIME / FILE_TOO_LARGE / EMPTY_FILE nếu object không tồn tại); OK → ghi đè mime/size thật vào row + verified=true; sau đó attach như T009; thay nhánh 400 placeholder của T009 ở `DmService`/`RoomMessageService` bằng gọi `verifyAndAttach`
- [x] T020 [US3] Integration test `chat-backend/src/test/java/com/example/chat/chat/attachment/AttachmentVerifyIT.java` (mock/fake `StorageClient` trả bytes giả): khai pdf nhưng magic-byte exe → 400 INVALID_MIME + delete được gọi + row DELETED; size thật vượt limit kind → 400 FILE_TOO_LARGE; object không tồn tại (chưa PUT / đã bị GC) → 400 với message "file đã hết hạn, vui lòng gửi lại"; hợp lệ → 200, row ATTACHED, mime/size = giá trị thật // FR-007, FR-008, SC-004

**Checkpoint**: mọi đường đưa file vào tin nhắn đều qua kiểm chứng nội dung

## Phase 6: User Story 4 — Dọn file mồ côi (P3)

**Goal**: PENDING quá 24h tự xoá; object dùng chung (forward) chỉ xoá khi message sống cuối cùng bị purge.

**Independent Test**: Row PENDING quá hạn → job xoá object + DELETED; row ATTACHED → giữ nguyên; purge message khi còn message khác tham chiếu → object giữ.

- [x] T021 [US4] Tạo `chat-backend/src/main/java/com/example/chat/chat/attachment/AttachmentGcJob.java`: `@Scheduled(cron = app.attachment.gc-cron)`, quét `findAllByStatusAndCreatedAtBefore(PENDING, now - orphanHours)` → `storage.delete` + status=DELETED; log số lượng đã dọn
- [x] T022 [US4] Sửa `chat-backend/src/main/java/com/example/chat/chat/message/MessageGcJob.java`: trước khi xoá object của message purge, query `countLiveMessagesReferencing` (kể cả soft-deleted chưa purge) — còn tham chiếu khác → chỉ purge message, giữ object + row; hết tham chiếu → xoá object + row DELETED; giữ tương thích message cũ chưa có attachment_id
- [x] T023 [P] [US4] Unit test `chat-backend/src/test/java/com/example/chat/chat/attachment/AttachmentGcJobTest.java`: PENDING quá hạn bị dọn; PENDING trong hạn giữ; ATTACHED giữ; storage.delete lỗi → row không đổi trạng thái (retry chu kỳ sau) // FR-009, FR-010, SC-005
- [x] T024 [P] [US4] Bổ sung nhánh test trong `chat-backend/src/test/java/com/example/chat/chat/message/` (test MessageGcJob hiện có nếu đã tồn tại, không thì tạo `MessageGcJobAttachmentTest.java`): purge message khi attachment còn được message khác tham chiếu → object giữ; message cuối cùng → object xoá

**Checkpoint**: toàn bộ 4 user story hoàn chỉnh

## Phase 7: Polish & Cross-Cutting

- [x] T025 [P] Cập nhật `docs-app-chat/api.md`: endpoint `GET /api/attachments/{id}/url`, delta contract gửi message (attachmentId), shape AttachmentPayload mới, mã lỗi mới; cập nhật `docs-app-chat/roadmap.md` đánh dấu feature 016
- [x] T026 [P] Rà soát log toàn feature: không log presigned URL/secret; các từ chối cấp quyền log WARN đúng format (userId + attachmentId) // FR-015
- [x] T027 Chạy `cd chat-backend && ./mvnw verify` — toàn bộ test backend xanh (kể cả regression 264+ test hiện có, đặc biệt các IT dm/room/pin/bookmark/forward/search bị chạm bởi T009–T010)
- [x] T028 Chạy `cd chat_frontend && dart format . && flutter test` — toàn bộ test frontend xanh (157+ test hiện có + test mới)
- [x] T029 Test thủ công end-to-end theo `specs/016-secure-attachment-access/quickstart.md` mục Smoke test (SC-001 → SC-006, FR-004) trên môi trường dev (`make up` + backend + frontend)

## Dependencies & Execution Order

```
Phase 1 (Setup) ──► Phase 2 (Foundational) ──► Phase 3 (US1 · P1 · MVP)
                                                    │
                                          ┌─────────┼──────────┐
                                          ▼         ▼          ▼
                                     Phase 4     Phase 5    Phase 6
                                     (US2·P1)    (US3·P2)   (US4·P3)
                                          └─────────┴──────────┘
                                                    ▼
                                             Phase 7 (Polish)
```

- Phase 4/5/6 độc lập với nhau sau khi Phase 3 xong (US2 cần payload mới của T010; US3 cần attach flow T009; US4 cần entity/repo Phase 2 + nên chạy sau T009 để có ATTACHED thật).
- Trong story: test task có thể viết song song với implementation ([P] khi khác file).

## Parallel Examples

- Phase 1: T002 ∥ T003 (sau T001).
- Phase 3: T013 ∥ T012 (FE model vs BE test); T015 ∥ T014 hoàn tất xong.
- Phase 6: T023 ∥ T024.
- Phase 7: T025 ∥ T026 rồi T027 → T028 → T029 tuần tự.

## Implementation Strategy

**MVP = Phase 1 + 2 + 3 (US1)**: tin nhắn mới đã an toàn tuyệt đối, đã có refresh FE. Sau đó Phase 4 (US2) để khoá được bucket trên dữ liệu thật — hai phase P1 này là ngưỡng deploy production. US3/US4 tăng cứng hoá, deploy sau được.

**Tổng**: 29 task — Setup 3, Foundational 5, US1 7, US2 3, US3 2, US4 4, Polish 5.
