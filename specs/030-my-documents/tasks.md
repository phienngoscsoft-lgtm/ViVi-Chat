# Tasks: My Documents — kho lưu trữ cá nhân

**Input**: Design documents from `/specs/030-my-documents/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/my-documents-api.yaml](contracts/my-documents-api.yaml)

**Tests**: Theo Constitution Nguyên tắc VI (NON-NEGOTIABLE) — bốn endpoint mới đều phải có integration test happy + error. Ngoài ra ba bất biến dễ vỡ nhất phải có test riêng, vì chúng hỏng âm thầm chứ không báo lỗi: kho là duy nhất khi tạo đồng thời (INV-01), bản sao sống độc lập với tin gốc (INV-07), và tệp dùng chung không bị dọn (INV-08).

**Organization**: Task nhóm theo user story để mỗi story triển khai và kiểm thử độc lập được.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: chạy song song được (khác file, không phụ thuộc task chưa xong)
- **[Story]**: user story mà task phục vụ (US1…US4)

## Path Conventions

- Backend: `chat-backend/src/main/java/com/example/chat/`, migration ở `chat-backend/src/main/resources/db/migration/`, test ở `chat-backend/src/test/java/com/example/chat/`
- Frontend: `chat_frontend/lib/`, test ở `chat_frontend/test/`

---

## Phase 1: Setup

**Purpose**: Hằng số, kênh, và cột dữ liệu — nền của mọi thứ còn lại. Chưa có hành vi nào thay đổi sau phase này.

- [X] T001 [P] Thêm `TYPE_SELF = "self"` và `isSelf()` vào `chat/conversation/ConversationEntity.java`, cạnh `TYPE_DM`/`TYPE_ROOM`. Không sửa schema — cột `type` là `varchar(8)` nên `'self'` vừa khít ([data-model.md](data-model.md) mục 1).
- [X] T002 [P] Thêm `self(userId)` → `"chat:self:" + userId` và `selfDmKey(userId)` → `"self:" + userId` vào `chat/dm/ChannelNames.java`, kèm javadoc nói rõ vì sao không dùng công thức dm-key hai chiều ([research.md](research.md) R2).
- [X] T003 Tạo migration `chat-backend/src/main/resources/db/migration/V50__attachment_storage_class.sql`: thêm `storage_class varchar(16) NOT NULL DEFAULT 'PERMANENT'` (CHECK trong `PERMANENT`/`TEMPORARY`) và `expires_at timestamptz` vào `attachments`, theo [data-model.md](data-model.md) mục 3.
- [X] T004 Thêm hai trường tương ứng vào `chat/attachment/AttachmentEntity.java` (`storageClass` dạng enum lồng, `expiresAt`), mặc định `PERMANENT` khi tạo mới. Chưa nơi nào ghi `TEMPORARY` ở đợt này — ghi rõ điều đó trong javadoc để người đọc sau không đi tìm luồng không tồn tại.
- [~] T005 [P] **BỎ** (thêm config chưa ai đọc là đúng thứ Nguyên tắc IV cấm; cột DB phải vào sớm vì không backfill được, còn config thêm lúc nào cũng như nhau) — Khai báo ngưỡng dung lượng kho trong `config/AppProperties.java` (kích thước tệp tối đa tính vào hạn mức, hạn mức mỗi tài khoản, thời hạn của tệp lưu tạm) kèm giá trị mặc định trong `application.yml`. Đợt 1 chỉ khai báo, chưa đọc ([research.md](research.md) R5).

**Checkpoint**: `./mvnw test` xanh, Flyway lên V50 sạch trên Testcontainers, hành vi hiện có không đổi.

---

## Phase 2: Foundational (Blocking Prerequisites)

**⚠️ CRITICAL**: Không story nào bắt đầu được trước khi phase này xong. Đây là kho, quyền truy cập kho, và cách kho xuất hiện trong danh sách hội thoại — mọi story đều dựa vào.

### Backend — cấp phát và bảo vệ kho

- [X] T006 Tạo `chat/mydocuments/MyDocumentsProvisioningService.java` với `getOrCreate(userId)`: tìm theo `dm_key = "self:<userId>"`, chưa có thì tạo `ConversationEntity` `type='self'` + một dòng `conversation_members` cho chính chủ. Bắt `DataIntegrityViolationException` rồi đọc lại — đây là nhánh xử lý hai thiết bị tạo cùng lúc (INV-01, SC-006).
- [X] T007 Tạo `chat/mydocuments/MyDocumentsAccessGuard.java`: `loadOwnedStore(callerId, conversationId)` trả về kho nếu đúng chủ, ném 403 `NOT_STORE_OWNER` nếu không. Mọi endpoint của feature đi qua guard này thay vì tự kiểm tra (Constitution II).
- [X] T008 Tạo `chat/mydocuments/MyDocumentsDtos.java` và `MyDocumentsController.java` với `GET /api/me/documents` — suy kho từ JWT, gọi provisioning, trả `MyDocumentsResponse` theo [contracts/my-documents-api.yaml](contracts/my-documents-api.yaml). Controller không chứa business logic (Constitution II).
- [X] T009 Chặn xoá/rời/ẩn kho: thêm nhánh từ chối cho hội thoại `type='self'` vào đường xoá hội thoại (`DELETE /api/conversations/{id}`) và đường rời nhóm, mã lỗi `STORE_NOT_DELETABLE` (FR-004, INV-05).

### Backend — kho trong danh sách hội thoại

- [X] T010 Thêm `toSelfSummary` vào `chat/conversation/ConversationsService.java`: `type = "self"`, `peer = null`, `name = null` (nhãn do client quyết), `unreadCount = 0` cứng (INV-03). Đảm bảo truy vấn tổng hợp danh sách nạp được cả hội thoại `self`, không chỉ `dm`/`room`.
- [X] T011 Chặn push tại nguồn: trong `notification/PushNotificationService.java`, bỏ qua tường minh mọi tin thuộc hội thoại `type='self'` trước khi dựng payload (FR-007, INV-04). Đặt kiểm tra ở điểm sớm nhất có thể để không tốn công tra thiết bị.

### Frontend — nhận diện kho

- [X] T012 [P] Thêm `isSelf` vào `chat_frontend/lib/data/models/conversation_summary.dart` (`type == 'self'`), cạnh `isRoom`. Kiểm tra `chatKey` trả về `conversationId` với kho vì `peer` là null.
- [X] T013 [P] Tạo `chat_frontend/lib/data/my_documents_repository.dart`: `fetchStore()` gọi `GET /api/me/documents`. Repository không import widget (Constitution II).
- [X] T014 Đăng ký kênh `chat:self:<userId>` trong `chat_frontend/lib/features/chat/global_chat_listener.dart`: nhánh riêng cho hội thoại `isSelf` thay vì rơi vào công thức dm-key hai chiều ([research.md](research.md) R2).
- [X] T015 Cho kho luôn hiển thị 0 chưa đọc ở client: bỏ qua hội thoại `isSelf` khi cộng badge trong `chat_frontend/lib/features/chat/state/conversation_ui_state.dart` (`totalUnreadCountProvider`) — phòng thủ hai lớp cùng T010.

### Test nền

- [X] T016 [P] Tạo `chat-backend/src/test/java/com/example/chat/chat/mydocuments/MyDocumentsControllerIT.java` với `@Nested` "Lấy kho cá nhân": gọi hai lần trả cùng `conversationId`; thiếu JWT → 401. `@DisplayName` tiếng Việt, trace `// FR-001`, `// FR-002`.
- [X] T017 [P] Thêm test đồng thời vào `MyDocumentsProvisioningServiceTest.java`: ba luồng cùng gọi `getOrCreate` cho một user → đúng một hội thoại được tạo (`// SC-006`, INV-01).
- [X] T018 [P] Thêm test vào `chat-backend/src/test/java/com/example/chat/notification/PushNotificationServiceTest.java`: tin thuộc hội thoại `self` → không gọi tới lớp gửi FCM (`// FR-007`).

**Checkpoint**: Kho tạo được, hiện trong danh sách hội thoại với 0 chưa đọc, không sinh push. Chưa gửi hay lưu được gì.

---

## Phase 3: User Story 1 — Cất nhanh một nội dung vừa nhận (P1) 🎯 MVP

**Goal**: Lưu một tin nhắn từ hội thoại bất kỳ vào kho bằng một thao tác, bản sao sống độc lập với tin gốc.

**Independent Test**: Lưu một tin có tệp, mở kho ở thiết bị hai xác nhận thấy, thu hồi tin gốc, xác nhận bản trong kho không đổi.

- [X] T019 [US1] Tách lõi sao chép của `chat/forward/ForwardService.java` thành `copyMessagesInto(callerId, messageIds, targetConversationId, channel, clientBatchId)`: giữ nguyên các quy tắc đang có (chặn tin đã thu hồi, chặn nhắc hẹn, sao chép đầy đủ `content_type` + tham chiếu nội dung, ghi `forwarded_from_message_id`, idempotency theo `clientBatchId`). `forward()` gọi lại lõi này — **refactor thuần, không đổi hành vi** ([plan.md](plan.md) Complexity Tracking).
- [X] T020 [US1] Chạy toàn bộ test forward hiện có, xác nhận xanh trước và sau T019. Đây là điều kiện để tin rằng refactor không gây hồi quy.
- [X] T021 [US1] Tạo `chat/mydocuments/MyDocumentsSaveService.java`: `save(callerId, messageIds, clientBatchId)` gọi provisioning lấy kho rồi ủy quyền cho lõi ở T019 với kênh `chat:self:<callerId>`. Không nhân bản quy tắc nào của forward.
- [X] T022 [US1] Mở rộng danh sách loại nội dung bị chặn: ngoài nhắc hẹn (đã có), chặn thêm tin hệ thống, nhật ký cuộc gọi và bình chọn với mã lỗi `SAVE_NOT_SUPPORTED` (FR-011). Đặt quy tắc ở một chỗ dùng chung cho cả forward và save.
- [X] T023 [US1] Thêm `POST /api/me/documents/saves` vào `chat/mydocuments/MyDocumentsController.java` theo contract — request `{messageIds, clientBatchId}`, trả `{batchId, created[]}`.
- [X] T024 [P] [US1] Thêm `saveToMyDocuments(messageIds)` vào `chat_frontend/lib/data/my_documents_repository.dart`, sinh `clientBatchId` phía client để retry không tạo bản sao thừa.
- [X] T025 [US1] Thêm mục "Lưu vào My Documents" vào `chat_frontend/lib/features/chat/widgets/message_action_overlay.dart` (mobile) và `message_hover_actions.dart` (desktop). Ẩn mục với tin hệ thống, nhật ký cuộc gọi, bình chọn, nhắc hẹn và tin đã thu hồi — cùng bộ điều kiện với T022 nhưng ở phía hiển thị (FR-011).
- [X] T026 [US1] Hiện xác nhận bằng `AppToast.show` sau khi lưu thành công, và thông báo lỗi rõ ràng khi tin vừa bị thu hồi (409 `MESSAGE_RECALLED`) — không im lặng nuốt lỗi.
- [X] T027 [P] [US1] Test IT cho `POST /api/me/documents/saves` trong `MyDocumentsControllerIT.java`: lưu thành công một tin text (`// FR-008`); lưu tin đã thu hồi → 409 (`// FR-011`); lưu tin của hội thoại mình không thuộc → 404.
- [X] T028 [P] [US1] Test độc lập bản sao trong `chat-backend/src/test/java/com/example/chat/chat/mydocuments/MyDocumentsSaveServiceTest.java`: sau khi thu hồi tin gốc, bản trong kho vẫn nguyên nội dung và vẫn trỏ tới attachment cũ (`// FR-009`, `// FR-010`, INV-07).
- [X] T029 [P] [US1] Test khoá INV-08 trong `chat-backend/src/test/java/com/example/chat/chat/attachment/AttachmentGcJobTest.java`: attachment đã gắn tin (`ATTACHED`) không nằm trong diện dọn dù quá hạn — bảo vệ tệp dùng chung giữa tin gốc và bản sao.

**Checkpoint**: US1 dùng được thật. Đây là ranh giới MVP nhỏ nhất có giá trị.

---

## Phase 4: User Story 2 — Tự gửi nội dung vào kho (P1)

**Goal**: Gửi trực tiếp văn bản, ảnh, video, tệp, tin nhắn thoại vào kho; trên máy tính kéo thả được từ hệ điều hành.

**Independent Test**: Gửi một dòng chữ và một tệp trên máy tính, thấy ngay trên điện thoại, không có thông báo đẩy và không có badge.

- [X] T030 [US2] Tạo `chat/mydocuments/MyDocumentsMessageService.java`: `sendMessage(callerId, req)` — lấy kho qua provisioning, ủy quyền persist cho `chat/message/MessageService.persist`, publish lên `chat:self:<callerId>`. Không outbox push (đối chiếu T011). Cùng khuôn với `RoomMessageService` nhưng không có membership guard phức tạp.
- [X] T031 [US2] Thêm `readHistory(callerId, before, limit)` vào cùng service, dùng lại đường đọc lịch sử tin nhắn hiện có — đây là nguồn dữ liệu cho tab All (FR-015).
- [X] T032 [US2] Tạo `chat/mydocuments/MyDocumentsMessageController.java` với `POST` và `GET /api/me/documents/messages` theo contract.
- [X] T033 [P] [US2] Thêm `sendMessage` và `fetchHistory` vào `chat_frontend/lib/data/my_documents_repository.dart`.
- [X] T034 [US2] Cho `chat_frontend/lib/features/chat/chat_screen.dart` mở được kho: nhánh gửi/đọc theo `isSelf` trỏ về repository mới thay vì đường DM. Giữ nguyên composer, không rẽ nhánh giao diện.
- [X] T035 [US2] Ẩn các lối vào không hỗ trợ trong kho (ghim, bình chọn, nhắc hẹn, gọi, thả cảm xúc) ở `chat_screen.dart` và `chat_frontend/lib/features/chat/widgets/composer_action_rail.dart` — ẩn hẳn, không hiện rồi báo lỗi (FR-027).
- [X] T036 [US2] Bật kéo thả tệp vào kho trên desktop/web, dùng lại cơ chế kéo thả của hội thoại thường (FR-013).
- [X] T037 [P] [US2] Test IT cho hai endpoint tin nhắn trong `MyDocumentsControllerIT.java`: gửi text thành công + đọc lại thấy (`// FR-012`); gọi không JWT → 401.
- [X] T038 [P] [US2] Test trong `chat-backend/src/test/java/com/example/chat/chat/mydocuments/MyDocumentsMessageServiceTest.java`: gửi tin vào kho publish đúng kênh `chat:self:<userId>` và **không** đẩy sự kiện push nào (`// FR-007`, `// FR-014`).

**Checkpoint**: Kho đã là nơi vừa nhận vừa tạo nội dung. Cả hai story P1 xong.

---

## Phase 5: User Story 3 — Tìm lại theo loại nội dung (P2)

**Goal**: Tab All · Photos · Files · Links · Texts, mỗi tab lọc đúng loại, có trạng thái rỗng riêng.

**Independent Test**: Nạp mỗi loại vài mục, duyệt từng tab, xác nhận lọc đúng và tab rỗng hiện chữ.

- [X] T039 [US3] Thêm `GET /api/conversations/{id}/texts` vào `chat/conversation/media/ConversationMediaController.java` + service tương ứng: trả tin `content_type = 'text'` không kèm link preview, phân trang cùng quy ước với ba endpoint đang có (FR-016).
- [X] T040 [P] [US3] Mở rộng `StorageTab` trong `chat_frontend/lib/features/chat/info/storage_screen.dart` thêm `all` và `texts`, giữ nguyên ba tab cũ để kho lưu trữ theo hội thoại không đổi hành vi.
- [X] T041 [US3] Tạo `chat_frontend/lib/features/chat/my_documents/my_documents_tab_bar.dart` — thanh tab cuộn ngang cho mobile theo thứ tự All · Photos · Files · Links · Texts, gắn vào màn kho.
- [X] T042 [US3] Nối tab All với dòng thời gian hội thoại (đường đọc ở T031) thay vì một truy vấn lọc riêng ([research.md](research.md) R4).
- [X] T043 [P] [US3] Trạng thái rỗng riêng cho từng tab, dùng lại `chat_frontend/lib/features/chat/info/widgets/empty_state.dart` với nội dung theo loại (FR-018).
- [X] T044 [P] [US3] Test IT cho endpoint `texts` trong `chat-backend/src/test/java/com/example/chat/chat/conversation/media/ConversationMediaControllerIT.java`: trả đúng tin văn bản, bỏ qua tin có link (`// FR-016`); người ngoài hội thoại → 403.
- [X] T045 [P] [US3] Widget test `chat_frontend/test/features/chat/my_documents/my_documents_tab_bar_test.dart`: đủ 5 tab, chuyển tab đổi nội dung, tab rỗng hiện chữ.

**Checkpoint**: Kho có giá trị lâu dài, không chỉ lúc mới dùng.

---

## Phase 6: User Story 4 — Lối vào luôn tìm thấy được (P3)

**Goal**: Icon cố định trên máy tính; thẻ giới thiệu có nút ghim trên điện thoại.

**Independent Test**: Mở kho từ thanh điều hướng ở mọi màn hình; bấm ghim rồi khởi động lại app, kho vẫn ở đầu danh sách.

- [X] T046 [P] [US4] Thêm biểu tượng kho vào `chat_frontend/lib/features/chat/widgets/nav_rail.dart` (nhóm icon phía dưới), mở thẳng kho (FR-020).
- [X] T047 [P] [US4] Tạo `chat_frontend/lib/features/chat/my_documents/my_documents_intro_card.dart`: thẻ giới thiệu nêu công dụng + nút "Ghim My Documents", hiển thị ở đầu dòng thời gian **kể cả khi kho đã có nội dung** (FR-022, FR-023).
- [X] T048 [US4] Nối nút ghim với đường ghim hội thoại hiện có, và ẩn nút khi kho đã được ghim.
- [X] T049 [US4] Cho panel thông tin bên phải hoạt động với kho: `chat_frontend/lib/features/chat/info/conversation_info_panel.dart` hiển thị Ảnh/Video, Tệp, Liên kết cho hội thoại `isSelf`, ẩn các mục không áp dụng (thành viên, nhắc hẹn nhóm, rời nhóm) (FR-021).
- [X] T050 [P] [US4] Widget test `chat_frontend/test/features/chat/my_documents/my_documents_intro_card_test.dart`: thẻ hiện khi kho rỗng và khi kho đã có nội dung; bấm ghim gọi đúng hành động; kho đã ghim thì ẩn nút.

**Checkpoint**: Tính năng tìm thấy được mà không cần ai chỉ.

---

## Phase 7: Polish & Cross-Cutting

- [X] T051 [P] Cập nhật `docs-app-chat/api.md`: mục "My Documents" với bốn endpoint mới, quy ước kênh `chat:self:<userId>`, và ghi rõ kho không sinh push/badge.
- [X] T052 [P] Cập nhật `docs-app-chat/huong-dan-su-dung.md`: cách dùng kho trên máy tính và điện thoại.
- [X] T053 [P] Ghi chú trong `docs-app-chat/data-model.md` về hai cột mới của `attachments` và trạng thái "chỉ ghi nhãn, chưa thực thi" ở đợt 1.
- [X] T054 Chạy `dart format .` trong `chat_frontend` và `./mvnw test` + `flutter test` toàn bộ, xanh cả hai.
- [ ] T055 Kiểm thử tay theo [quickstart.md](quickstart.md) — bắt buộc mục 3 (không thông báo, không badge) trên đủ bốn nền tảng Android, iOS, web, desktop, vì đây là bốn đường vẽ thông báo khác nhau.

---

## Dependencies

```text
Phase 1 (Setup)
    ↓
Phase 2 (Foundational) ← chặn tất cả story
    ↓
    ├── Phase 3 (US1 — lưu một chạm)      ← MVP nhỏ nhất
    ├── Phase 4 (US2 — gửi trực tiếp)     ← độc lập với US1
    ├── Phase 5 (US3 — tab)               ← tab All cần T031 của US2
    └── Phase 6 (US4 — lối vào)           ← độc lập
    ↓
Phase 7 (Polish)
```

**Phụ thuộc chéo duy nhất**: T042 (tab All) cần đường đọc lịch sử ở T031. Nếu muốn làm US3 trước US2, tách T031 lên Phase 2.

## Parallel Execution

- **Phase 1**: T001, T002, T005 song song (khác file). T003 → T004 tuần tự.
- **Phase 2**: T012, T013 song song; ba task test T016–T018 song song sau khi code tương ứng xong.
- **Phase 3**: T024 song song với T021–T023 (frontend/backend khác nhánh); T027–T029 song song.
- **Phase 5**: T040, T043 song song với T039; T044, T045 song song.
- **Phase 6**: T046, T047 song song; T050 sau T047.

## Implementation Strategy

**MVP tối thiểu**: Phase 1 → 2 → 3 (T001–T029). Đủ để lưu nội dung từ hội thoại vào kho và mở kho ở thiết bị khác — tự nó đã dùng được hàng ngày.

**Đợt 1 đầy đủ**: T001–T055.

**Ngoài đợt này**: dung lượng, nội dung lưu tạm hết hạn, màn dọn dẹp, bộ sưu tập — xem mục "Ngoài phạm vi đợt 1" trong [spec.md](spec.md).

**Tổng**: 55 task · US1 11 task · US2 9 task · US3 7 task · US4 5 task · nền 18 task · polish 5 task.
