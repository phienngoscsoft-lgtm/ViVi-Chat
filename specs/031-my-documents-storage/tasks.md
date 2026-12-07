# Tasks: My Documents đợt 2 — dung lượng, lưu tạm và dọn dẹp

**Input**: Design documents from `/specs/031-my-documents-storage/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/my-documents-storage-api.yaml](contracts/my-documents-storage-api.yaml), [contracts/realtime-events.md](contracts/realtime-events.md)

**Tests**: Theo Constitution Nguyên tắc VI (NON-NEGOTIABLE) — bốn endpoint mới đều phải có integration test happy + error. Ngoài ra năm rủi ro ở phụ lục [research.md](research.md) phải có test riêng, vì chúng hỏng **âm thầm**: tệp dùng chung bị xoá lây, tệp lưu hai lần bị tính hai lần, nội dung lưu tạm lọt vào dung lượng, hạ hạn mức làm mất dữ liệu, và kho phát sinh push.

**Organization**: Task nhóm theo user story, khớp bốn lát cắt ở [plan.md](plan.md) — lát 0 (Phase 1+2) → lát 1 (US1) → lát 2 (US2) → lát 3 (US3).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: chạy song song được (khác file, không phụ thuộc task chưa xong)
- **[Story]**: user story mà task phục vụ (US1…US3)

## Path Conventions

- Backend: `chat-backend/src/main/java/com/example/chat/`, migration ở `chat-backend/src/main/resources/db/migration/`, test ở `chat-backend/src/test/java/com/example/chat/`
- Frontend: `chat_frontend/lib/`, test ở `chat_frontend/test/`

---

## Phase 1: Setup — cấu hình hạn mức

**Purpose**: Đưa hạn mức, ngưỡng cảnh báo, TTL và cron thành cấu hình có tên. Chưa hành vi nào đổi sau phase này.

- [X] T001 [P] Thêm record `MyDocuments(int quotaMb, int warnPercent, int temporaryTtlDays, String expiryCron)` vào `chat-backend/src/main/java/com/example/chat/config/AppProperties.java`, kèm compact constructor điền mặc định (100 / 80 / 30 / `0 0 3 * * *`) và một method `quotaBytes()` quy đổi một lần. Theo cách `Storage` và `Attachment` đang làm — không thêm quy ước mới ([research.md](research.md) R7).
- [X] T002 [P] Khai báo `app.my-documents.*` trong `chat-backend/src/main/resources/application.yml` với 4 biến env `APP_MY_DOCUMENTS_QUOTA_MB`, `APP_MY_DOCUMENTS_WARN_PERCENT`, `APP_MY_DOCUMENTS_TEMPORARY_TTL_DAYS`, `APP_MY_DOCUMENTS_EXPIRY_CRON`; comment nêu rõ cron đặt sau `MessageGcJob` (02:00) và `AttachmentGcJob` (02:30).
- [X] T003 [P] Thêm 4 biến tương ứng kèm giá trị mặc định vào `.env.example`, đặt cạnh nhóm `APP_ATTACHMENT_*`.

**Checkpoint**: `./mvnw test` xanh, ứng dụng khởi động với cấu hình mặc định, chưa nơi nào đọc tới.

---

## Phase 2: Foundational (Blocking Prerequisites)

**⚠️ CRITICAL**: Không story nào bắt đầu được trước khi phase này xong. Đây là bảng `my_document_items` và hai đường ghi vào nó — mọi story đều đọc từ đó.

### Nền dữ liệu

- [X] T004 Tạo `chat-backend/src/main/resources/db/migration/V52__my_document_items.sql`: bảng + 4 index + CHECK `(storage_class = 'TEMPORARY') = (expires_at IS NOT NULL)` + câu backfill từ nội dung kho đang có, đúng DDL ở [data-model.md](data-model.md) mục 1. Backfill dùng `ON CONFLICT DO NOTHING` để migration chạy lại được.
- [X] T005 Tạo `chat-backend/src/main/resources/db/migration/V53__drop_attachment_storage_class.sql`: `ALTER TABLE attachments DROP COLUMN storage_class, DROP COLUMN expires_at`. Migration **riêng** với V52 để lùi được phần dọn mà không mất phần nạp ([data-model.md](data-model.md) mục 2).
- [X] T006 [P] Tạo `chat/mydocuments/MyDocumentsItemEntity.java` ánh xạ bảng mới, với enum lồng `StorageClass { PERMANENT, TEMPORARY }` và `Kind { IMAGE, VIDEO, FILE, AUDIO }`. Javadoc nêu rõ vì sao diện lưu trữ thuộc mục chứ không thuộc tệp ([research.md](research.md) R1) — đây là câu hỏi đầu tiên người đọc sau sẽ đặt ra.
- [X] T007 [P] Tạo `chat/mydocuments/MyDocumentsItemRepository.java` với 5 truy vấn: tổng `usedBytes` (distinct theo `attachment_id`, chỉ `PERMANENT`), phân rã theo `kind`, liệt kê phân trang theo `size_bytes DESC` / `created_at DESC`, tìm mục quá hạn, và tìm dòng mồ côi. SQL tổng và phân rã lấy nguyên từ [data-model.md](data-model.md) mục 3.
- [X] T008 Gỡ `storageClass` + `expiresAt` (và enum `StorageClass`) khỏi `chat/attachment/AttachmentEntity.java`. Chạy sau T005 để entity và schema không lệch nhau lúc nào. **Nơi duy nhất còn tham chiếu là `chat-backend/src/test/java/com/example/chat/chat/attachment/AttachmentGcJobTest.java:136`** — xoá assertion đó trong cùng task, nếu không cả bộ test không compile.

### Hai đường ghi mục

- [X] T009 Tạo `chat/mydocuments/MyDocumentsItemWriter.java` — điểm **duy nhất** sinh dòng `my_document_items` từ một tin trong kho: bỏ qua tin không có tệp, suy `kind` từ `content_type`, chụp `size_bytes` từ `attachments`. Ở phase này luôn ghi `PERMANENT`; nhánh lưu tạm cắm vào ở US3.
- [X] T010 Gọi `MyDocumentsItemWriter` từ `chat/mydocuments/MyDocumentsMessageService.java` sau khi tin được lưu (đường gửi thẳng vào kho), trong cùng transaction.
- [X] T011 Gọi `MyDocumentsItemWriter` cho từng bản sao có tệp trong `chat/mydocuments/MyDocumentsSaveService.java` (đường lưu từ hội thoại khác), trong cùng transaction với lõi sao chép.

### Lõi dọn tệp dùng chung

- [X] T012 Tạo `chat/attachment/AttachmentReferenceCleaner.java`: chuyển nguyên logic `MessageGcJob.cleanupAttachmentOf` sang đây — đếm tin còn tham chiếu, chỉ xoá object + đánh dấu `DELETED` khi về 0, giữ cả nhánh tin cũ chỉ có `attachment_url`. Giữ nguyên hành vi, không "tiện tay" sửa gì ([plan.md](plan.md) Complexity Tracking).
- [X] T013 Sửa `chat/message/MessageGcJob.java` gọi `AttachmentReferenceCleaner` thay cho method riêng đã tách.

### Test nền

- [X] T014 [P] Test migration trong `chat-backend/src/test/java/com/example/chat/chat/mydocuments/MyDocumentsItemMigrationIT.java`: kho có sẵn ảnh + tệp + văn bản trước khi migrate → sau V52 có đúng số dòng cho nội dung **có tệp**, tất cả `PERMANENT`, `expires_at` null; tin văn bản không sinh dòng.
- [X] T015 [P] Test hồi quy sau refactor trong `chat-backend/src/test/java/com/example/chat/chat/message/MessageGcJobIT.java`: tin soft-deleted quá hạn với tệp còn tin khác tham chiếu → object **không** bị xoá; khi là tin cuối → object bị xoá. Khoá lại hành vi trước và sau T012.
- [X] T016 [P] Test hai đường ghi trong `chat-backend/src/test/java/com/example/chat/chat/mydocuments/MyDocumentsItemWriterIT.java`: gửi thẳng một ảnh vào kho → sinh 1 dòng đúng `kind`/`size_bytes`; lưu một tệp từ DM vào kho → sinh 1 dòng trỏ **cùng** `attachment_id` với tin gốc (030 INV-06).

**Checkpoint**: `./mvnw test` xanh, Flyway lên V53 sạch trên Testcontainers, hành vi người dùng thấy được chưa đổi.

---

## Phase 3: User Story 1 — Biết kho đang dùng bao nhiêu (P1) 🎯 MVP

**Goal**: Người dùng mở kho là thấy mức đã dùng trên hạn mức, phân rã theo loại, và cảnh báo khi gần đầy.

**Independent Test**: Lưu vài tệp kích thước biết trước → mở màn dung lượng → con số khớp tổng thật và phân rã cộng lại bằng tổng ([quickstart.md](quickstart.md) mục 1).

### Backend

- [X] T017 [US1] (`// FR-001`) Tạo `chat/mydocuments/MyDocumentsStorageService.java`: `usage(ownerId)` trả `usedBytes`, `quotaBytes`, `warnPercent`, `state` (`OK` / `NEAR_FULL` / `OVER_QUOTA`), phân rã theo `kind`, và tóm tắt nội dung lưu tạm (`count`, `bytes`, `nextExpiryAt`). Trạng thái suy ở server để bốn nền tảng không lặp lại phép so ngưỡng.
- [X] T018 [US1] Thêm DTO dung lượng vào `chat/mydocuments/MyDocumentsDtos.java` và tạo `chat/mydocuments/MyDocumentsStorageController.java` với `GET /api/me/documents/storage`, đúng schema `StorageUsageResponse` trong [contracts/my-documents-storage-api.yaml](contracts/my-documents-storage-api.yaml). Kho tự tạo nếu chưa có, như đường của đợt 1.
- [X] T019 [US1] IT trong `chat-backend/src/test/java/com/example/chat/chat/mydocuments/MyDocumentsStorageIT.java` — `@Nested` "GET /api/me/documents/storage": kho trống → 0; 3 ảnh + 1 tệp → tổng khớp và phân rã cộng lại bằng tổng (`// FR-005`); thêm tin văn bản → dung lượng không đổi; thiếu token → 401.
- [X] T020 [US1] IT cùng file, `@Nested` "Không tính trùng và không tính nội dung ngoài kho": lưu cùng một tin hai lần → `usedBytes` không đổi (`// FR-002`); gửi tệp vào một DM → dung lượng kho không đổi (`// FR-004`).

### Frontend

- [X] T021 [P] [US1] Tạo `chat_frontend/lib/data/models/my_documents_storage.dart`: `MyDocumentsStorage` (usedBytes, quotaBytes, warnPercent, state, breakdown, temporary) + `parse` từ JSON. Không import widget.
- [X] T022 [P] [US1] Thêm `fetchStorage()` vào `chat_frontend/lib/data/my_documents_repository.dart` gọi `GET /api/me/documents/storage`, cùng provider Riverpod cho trạng thái dung lượng.
- [X] T023 [US1] Tạo `chat_frontend/lib/features/chat/my_documents/storage_usage_card.dart`: thanh tiến trình, "đã dùng X / Y", phân rã theo loại. Ba trạng thái màu theo `state` — không tự tính ngưỡng ở client (FR-008).
- [X] T024 [US1] Gắn thẻ dung lượng vào kho sao cho mở được trong **không quá 2 thao tác** (FR-006): trên máy tính đặt trong panel thông tin kho (`chat_frontend/lib/features/chat/info/conversation_info_panel.dart`), trên điện thoại đặt dưới thẻ giới thiệu ở đầu dòng thời gian.
- [X] T025 [US1] Hiện cảnh báo gần đầy / đã vượt kèm nút mở màn dọn dẹp (FR-007), trong `chat_frontend/lib/features/chat/my_documents/storage_usage_card.dart`. Ở lát này nút có thể tạm vô hiệu — màn dọn dẹp thuộc US2.
- [X] T026 [P] [US1] Widget test `chat_frontend/test/features/chat/my_documents/storage_usage_card_test.dart`: ba trạng thái render đúng nhãn và màu; phân rã 0 byte không vẽ dòng rỗng.

**Checkpoint**: SC-001 và SC-002 kiểm được. Dừng ở đây vẫn có sản phẩm dùng được — người dùng biết mình đang ở đâu so với trần.

---

## Phase 4: User Story 2 — Dọn dẹp để lấy lại chỗ (P2)

**Goal**: Màn dọn dẹp sắp theo dung lượng giảm dần, xem trước được, nhảy về tin gốc được, chọn nhiều và xoá một lượt.

**Independent Test**: Mở màn dọn dẹp trên kho nhiều loại nội dung → kiểm thứ tự → chọn vài mục lớn nhất → xoá → đối chiếu dung lượng trước/sau ([quickstart.md](quickstart.md) mục 3 và 4).

### Backend

- [X] T027 [US2] Tạo `chat/mydocuments/MyDocumentsCleanupService.java` với `list(...)`: phân trang theo con trỏ mờ, `sort=size_desc` mặc định, lọc theo `kind` và `storageClass`, kèm `sourceMessageId` / `sourceConversationId` suy từ `forwarded_from_message_id` — trả null khi nguồn không còn (FR-021).
- [X] T028 [US2] Thêm `deleteItems(ownerId, messageIds)` vào cùng service: kiểm quyền sở hữu từng id (403 nếu lệch), rồi trong một transaction — xoá dòng `my_document_items`, gọi `MessagePurgeService.purge`, gọi `AttachmentReferenceCleaner`. Idempotent với id đã xoá (FR-022, FR-023, FR-024).
- [X] T029 [US2] Phát `documents.items_removed` qua outbox (không publish thẳng trong transaction) với `reason: "manual"` và `usedBytes` sau khi xoá, theo [contracts/realtime-events.md](contracts/realtime-events.md).
- [X] T030 [US2] Thêm `GET /api/me/documents/items` và `POST /api/me/documents/items/delete` vào `chat/mydocuments/MyDocumentsStorageController.java` + DTO tương ứng trong `MyDocumentsDtos.java`, đúng contract.
- [X] T031 [US2] IT trong `chat-backend/src/test/java/com/example/chat/chat/mydocuments/MyDocumentsCleanupIT.java` — `@Nested` "Liệt kê": sắp đúng theo kích thước giảm dần (`// FR-018`); lọc theo `kind` và `storageClass` (`// FR-019`); phân trang không bỏ sót không lặp.
- [X] T032 [US2] IT cùng file, `@Nested` "Xoá hàng loạt": xoá 3 mục → `deletedCount`/`freedBytes`/`usedBytes` đúng (`// FR-025`); id của người khác → 403; id không tồn tại → bỏ qua, không lỗi.
- [X] T033 [US2] IT cùng file, `@Nested` "Tệp dùng chung không bị vạ lây" — **rủi ro cao nhất của feature**: lưu ảnh từ DM vào kho → xoá mục trong kho → tin ở DM vẫn tải được ảnh và object còn trên storage (`// FR-015, FR-024, SC-006`); xoá nốt tin ở DM → object mới bị xoá.

### Frontend

- [X] T034 [P] [US2] Thêm `fetchCleanupItems(...)` và `deleteItems(...)` vào `chat_frontend/lib/data/my_documents_repository.dart`, cùng model mục dọn dẹp trong `chat_frontend/lib/data/models/my_documents_storage.dart`.
- [X] T035 [US2] Tạo `chat_frontend/lib/features/chat/my_documents/documents_cleanup_screen.dart`: danh sách sắp theo kích thước giảm dần, mỗi dòng hiện kích thước + thời điểm lưu, bộ lọc theo loại và nhóm lưu tạm, cuộn phân trang.
- [X] T036 [US2] (`// FR-017`) Thêm route màn dọn dẹp vào `chat_frontend/lib/core/router.dart` và lối vào từ `chat_frontend/lib/features/chat/my_documents/my_documents_tab_bar.dart` + từ cảnh báo ở thẻ dung lượng (kích hoạt nút đã đặt ở T025).
- [X] T037 [US2] Chế độ chọn nhiều + thanh hành động + hộp xác nhận nêu số mục và dung lượng sẽ giải phóng, trong `documents_cleanup_screen.dart`. Dùng `AppToast.show` cho thông báo kết quả, không dùng `SnackBar` (quy ước dự án).
- [X] T038 [US2] Xem trước nội dung ngay tại màn (FR-020) và hành động "về tin nhắn gốc" (FR-021) — dùng lại bộ xem của `chat_frontend/lib/features/chat/info/media_item_viewer.dart`; nguồn không còn thì hiện thông báo và **giữ nguyên** mục.
- [X] T039 [US2] Nghe `documents.items_removed` trên kênh kho trong `chat_frontend/lib/features/chat/global_chat_listener.dart`: gỡ mục khỏi dòng thời gian, khỏi màn dọn dẹp đang mở, và cập nhật thanh dung lượng (`// FR-026, SC-007`).
- [X] T040 [P] [US2] Widget test `chat_frontend/test/features/chat/my_documents/documents_cleanup_screen_test.dart`: thứ tự sắp xếp; chọn nhiều rồi xác nhận gọi đúng repository; nguồn mất thì hành động "về tin gốc" bị vô hiệu.

**Checkpoint**: SC-003 và SC-006 kiểm được. Dừng ở đây vẫn có sản phẩm trọn vẹn — đo được và dọn được, chỉ chưa có lưu tạm.

---

## Phase 5: User Story 3 — Vượt trần vẫn lưu được, dưới dạng lưu tạm (P3)

**Goal**: Kho đầy thì nội dung mới vào diện lưu tạm 30 ngày thay vì bị chặn, có nhãn cảnh báo, giữ lại được, và tự dọn khi hết hạn.

**Independent Test**: Chạy với `APP_MY_DOCUMENTS_QUOTA_MB=1`, lưu tới khi vượt trần, lưu thêm một tệp → vào kho với nhãn lưu tạm; ép `expires_at` về quá khứ rồi chạy job → mục biến mất ([quickstart.md](quickstart.md) mục 5).

### Backend

- [X] T041 [US3] Tạo `chat/mydocuments/MyDocumentsStorageClassifier.java`: `classify(ownerId)` trả `PERMANENT` khi `usedBytes < quotaBytes`, ngược lại `TEMPORARY` + `expiresAt = now + ttl`. Đọc trạng thái **trước** lượt lưu, không khoá bảng ([research.md](research.md) R3).
- [X] T042 [US3] Cắm classifier vào `chat/mydocuments/MyDocumentsItemWriter.java` thay cho hằng `PERMANENT` của T009 — một điểm quyết định duy nhất cho cả hai đường ghi (FR-009).
- [X] T043 [US3] Thêm `keepPermanently(ownerId, messageId)` vào `chat/mydocuments/MyDocumentsCleanupService.java`: đủ chỗ thì chuyển `PERMANENT` + xoá `expires_at` và phát `documents.item_kept`; không đủ chỗ thì 409 `QUOTA_EXCEEDED`; mục đã dài hạn thì trả 200 (idempotent). Thêm `POST /api/me/documents/items/{messageId}/keep` vào controller (FR-013).
- [X] T044 [US3] Tạo `chat/mydocuments/MyDocumentsExpiryJob.java` với `@Scheduled(cron = "${app.my-documents.expiry-cron}")`: quét mục quá hạn, xoá theo đúng đường của T028, gom theo chủ kho để mỗi người nhận **một** sự kiện `documents.items_removed` với `reason: "expired"`. Lỗi một mục không làm hỏng cả đợt — log rồi đi tiếp, như hai GC job đang làm ([research.md](research.md) R5).
- [X] T045 [US3] Dọn dòng mồ côi trong cùng job: dòng có `message_id` không còn trong `messages` thì xoá, đi qua cùng bước kiểm tham chiếu object ([data-model.md](data-model.md) mục 5).
- [X] T046 [US3] Đính `storageClass` + `expiresAt` vào payload tin nhắn **chỉ khi** hội thoại là kho, ở **cả ba** đường: đọc lịch sử và **publish tin mới** trong `chat/mydocuments/MyDocumentsMessageService.java`, cùng các endpoint kho lưu trữ theo hội thoại (`chat/conversation/media/ConversationMediaService.java`) — theo [contracts/realtime-events.md](contracts/realtime-events.md). Bỏ sót đường publish thì thiết bị khác nhận tin lưu tạm mà không có nhãn cho tới lần tải lại. Hội thoại 1-1 và nhóm không bao giờ có hai trường này (`// FR-028`).
- [X] T047 [US3] IT trong `chat-backend/src/test/java/com/example/chat/chat/mydocuments/MyDocumentsTemporaryIT.java` — `@Nested` "Phân loại khi lưu": kho dưới trần → `PERMANENT` không mốc hết hạn (`// FR-009`); kho vượt trần → lưu vẫn **thành công** và mục là `TEMPORARY` + hết hạn đúng TTL (`// FR-010, FR-011`); nội dung lưu tạm không làm tăng `usedBytes` (`// FR-003`).
- [X] T048 [US3] IT cùng file, `@Nested` "Giữ dài hạn": còn chỗ → 200 và `usedBytes` tăng đúng; không còn chỗ → 409 `QUOTA_EXCEEDED`; mục đã dài hạn → 200 idempotent (`// FR-013`).
- [X] T049 [US3] IT cùng file, `@Nested` "Dọn hết hạn": mục quá hạn → bị xoá và dung lượng giải phóng (`// FR-014`); mục chưa tới hạn → còn nguyên; tệp dùng chung với tin ngoài kho → tin đó vẫn tải được (`// FR-015`).
- [X] T050 [US3] IT trong cùng file, `@Nested` "Đổi hạn mức không phá dữ liệu": hạ `quotaMb` xuống dưới mức đang dùng → không dòng nào đổi `storage_class`, không dòng nào bị xoá, `state` chuyển `OVER_QUOTA` (`// FR-016`).

### Frontend

- [X] T051 [P] [US3] Thêm `storageClass` + `expiresAt` vào `chat_frontend/lib/data/models/message.dart` (nullable, chỉ có với kho) và `keepItem(messageId)` vào `chat_frontend/lib/data/my_documents_repository.dart`.
- [X] T052 [US3] Tạo `chat_frontend/lib/features/chat/my_documents/temporary_badge.dart`: nhãn "còn N ngày" với ba mức độ khẩn theo thời gian còn lại (FR-012).
- [X] T053 [US3] Gắn nhãn vào ba nơi người dùng gặp mục lưu tạm: bong bóng tin trong kho, ô nội dung ở `chat_frontend/lib/features/chat/info/storage_screen.dart`, và dòng ở màn dọn dẹp.
- [X] T054 [US3] Thêm hành động "giữ dài hạn" và "tải về" trên mục lưu tạm (FR-012, FR-013), trong `chat_frontend/lib/features/chat/my_documents/documents_cleanup_screen.dart`; lỗi 409 hiển thị lý do kèm gợi ý dọn bớt.
- [X] T055 [US3] Nghe `documents.item_kept` trong `chat_frontend/lib/features/chat/global_chat_listener.dart` để thiết bị khác gỡ nhãn hết hạn.
- [X] T056 [P] [US3] Widget test `chat_frontend/test/features/chat/my_documents/temporary_badge_test.dart`: nhãn hiển thị đúng số ngày còn lại ở các mốc; mục `PERMANENT` không vẽ nhãn.

**Checkpoint**: SC-004 và SC-005 kiểm được. Toàn bộ spec đã có hành vi.

---

## Phase 6: Polish & Cross-Cutting

- [X] T057 [P] Cập nhật `docs-app-chat/api.md`: 4 endpoint mới, mã lỗi `QUOTA_EXCEEDED`, và hai sự kiện realtime của kho.
- [X] T058 [P] Cập nhật `docs-app-chat/roadmap.md`: đánh dấu đợt 2 của My Documents, ghi rõ phần còn lại (bộ sưu tập, hạn mức theo gói) vẫn ngoài phạm vi.
- [X] T059 [P] Ghi chú vào `specs/030-my-documents/data-model.md` mục 3 rằng hai cột trên `attachments` đã được thay bằng `my_document_items` ở feature 031, kèm liên kết — để người đọc spec cũ không đi tìm cột không còn tồn tại.
- [X] T060 IT trong `chat-backend/src/test/java/com/example/chat/notification/MyDocumentsNoPushIT.java`: xoá hàng loạt, giữ dài hạn, và job hết hạn → 0 lượt gọi push (`// FR-027, SC-008`). Trong cùng file thêm một test hồi quy cho FR-029: tin đang được bookmark mà bị xoá khỏi kho → bookmark của hội thoại khác không đổi, thẻ phân loại không đổi.
- [X] T061 Chạy `dart format .` trong `chat_frontend`, `./mvnw verify` trong `chat-backend`, `flutter test` — tất cả xanh trước khi mở PR.
- [ ] T062 Kiểm thử tay theo [quickstart.md](quickstart.md) đủ 8 mục. Bắt buộc mục 4 (tệp dùng chung) và mục 8 (không thông báo, đủ bốn nền tảng) — hai thứ này không có test tự động nào thay thế được hoàn toàn.

---

## Dependencies

```text
Phase 1 (Setup)
   └─► Phase 2 (Foundational) ─┬─► Phase 3 (US1 — đo)      ─► có thể giao
                               │        │
                               │        └─► Phase 4 (US2 — dọn) ─► có thể giao
                               │                 │
                               └─────────────────┴─► Phase 5 (US3 — lưu tạm)
                                                          └─► Phase 6 (Polish)
```

- **US1 độc lập** với US2 và US3 — chỉ cần Phase 2.
- **US2 phụ thuộc US1** ở mức giao diện (cảnh báo dẫn vào màn dọn dẹp) nhưng backend độc lập; làm song song được nếu chia hai người.
- **US3 phụ thuộc US2** thật sự: đường xoá của T028 là thứ job hết hạn dùng lại.
- T005 (drop cột) phải xong trước T008 (gỡ trường entity).
- T012 (tách cleaner) phải xong trước T028 (xoá trong kho dùng nó).

## Cơ hội chạy song song

- **Phase 1**: T001, T002, T003 — ba file khác nhau.
- **Phase 2**: T006 và T007 song song sau khi T004 xong; T014, T015, T016 song song sau khi phần code tương ứng xong.
- **Phase 3**: T021, T022 song song với backend T017–T020.
- **Phase 4**: T034 song song với T027–T033; T040 song song với các task UI khác.
- **Phase 5**: T051 song song với backend T041–T050.
- **Phase 6**: T057, T058, T059 — ba file tài liệu khác nhau.

## Implementation Strategy

**MVP = Phase 1 + 2 + 3** (US1). Giao được: người dùng thấy kho dùng bao nhiêu trên hạn mức, có cảnh báo khi gần đầy. Chưa dọn được, chưa có lưu tạm — nhưng không có gì hứa suông với người dùng.

**Gia số 2 = + Phase 4** (US2). Đây là điểm dừng tự nhiên nhất nếu phải cắt phạm vi: đo được và dọn được là một sản phẩm trọn vẹn, hạn mức trở thành ràng buộc quản lý được.

**Gia số 3 = + Phase 5** (US3). Đóng nốt tình huống xấu nhất — kho đầy mà người dùng vẫn cất được nội dung.

**Tổng**: 62 task — 3 setup, 13 nền tảng, 10 (US1), 14 (US2), 16 (US3), 6 polish.
