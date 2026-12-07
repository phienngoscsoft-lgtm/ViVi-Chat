# Tasks: Gửi tin nhắn tin cậy kiểu Zalo (hàng đợi gửi)

**Input**: Design documents from `specs/033-reliable-message-outbox/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Theo Constitution (Nguyên tắc VI) — IT cho 3 endpoint gửi (replay/đồng thời/validation); unit test cho engine hàng đợi, classifier, comparator.

**Organization**: Theo user story. Chống trùng phía server (nền của US4) được đưa lên Foundational vì tự gửi lại ở US1/US3 chỉ an toàn khi server đã chặn trùng.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: chạy song song được (file khác nhau, không phụ thuộc task chưa xong)
- **[Story]**: US1–US4 theo spec.md

---

## Phase 1: Setup

- [X] T001 Ghi baseline test đỏ phía frontend trước khi sửa: `cd chat_frontend && flutter test --reporter json > /private/tmp/claude-501/-Users-phiennv-my-projects-app-chat/79ef8086-3eb6-4760-bb24-ad477f558e69/scratchpad/fe-baseline.json` rồi trích danh sách test fail ra `fe-baseline-failed.txt` cùng thư mục

---

## Phase 2: Foundational (chặn các story)

### Backend — chống trùng thật sự + không phát lại side-effect

- [X] T002 Thêm `void lockClientMessageId(String senderId, String clientMessageId)` vào `chat-backend/src/main/java/com/example/chat/chat/message/MessageRepositoryCustom.java` và implement trong `MessageRepositoryImpl.java`: `SELECT pg_advisory_xact_lock(hashtextextended(:key, 0))` với `key = senderId + ":" + clientMessageId` (dùng `NamedParameterJdbcTemplate` như các method `jdbc*` sẵn có, gọi `flushJpaState()` trước) — javadoc giải thích vì sao không dùng unique index (bảng phân vùng, research R1)
- [X] T003 Trong `chat-backend/src/main/java/com/example/chat/chat/message/MessageService.java`: đổi `record Persisted(MessageEntity message, MessageEntity parent)` thành thêm `boolean replayed`; trong `persist` gọi `messageRepo.lockClientMessageId` TRƯỚC `jdbcFindBySenderIdAndClientMessageId`; nhánh tìm thấy trả `replayed=true` + `log.debug("Replay clientMessageId senderId={} messageId={}", …)`; nhánh lưu mới trả `replayed=false`. Cập nhật mọi chỗ `new Persisted(` trong file
- [X] T004 [P] Thêm `@Size(max = 64)` cho `clientMessageId` trong `chat-backend/src/main/java/com/example/chat/chat/dm/DmDtos.java` (`SendMessageRequest`) — comment: cột `messages.client_message_id` varchar(64)
- [X] T005 `chat-backend/src/main/java/com/example/chat/chat/dm/DmService.java`: đổi `persistDmMessage` trả `MessageService.Persisted` (hoặc record nhỏ gồm persisted + payload); trong `send`, khi `replayed` → trả `Mono.just(payload.withSenderName(senderName))` ngay, bỏ qua link preview, `outboxService.saveEvent`, `conversation.joined`, `message.notify` (FR-024)
- [X] T006 [P] `chat-backend/src/main/java/com/example/chat/chat/room/RoomMessageService.java`: sau `messageService.persist`, nếu `persisted.replayed()` → dựng payload (withSenderIdentity + withSenderRole) và `return Mono.just(payload)`, bỏ qua link preview / outbox / `notifyInvisibleMembers`
- [X] T007 [P] `chat-backend/src/main/java/com/example/chat/chat/mydocuments/MyDocumentsMessageService.java`: nếu `replayed` → bỏ qua `itemWriter.record`, link preview, outbox; trả payload `withStorageClass`
- [X] T008 Rà các caller khác của `messageService.persist` (`AppointmentService`, `PollService`) biên dịch được với record mới (không cần đổi hành vi); chạy `cd chat-backend && ./mvnw -q -DskipTests compile`

### Frontend — lớp lưu trữ hàng đợi

- [X] T009 [P] Tạo `chat_frontend/lib/data/outbox/outbox_entry.dart`: `OutboxTargetKind {dm, room, self}`, `OutboxTarget(kind, conversationId)` + `conversationKey`, `OutboxEntryState {queued, waiting, sending, failed}`, `PendingFile`, `OutboxPayload` (text, replyToMessageId, stickerId, contact, location, mentionedUserIds, mentionsAll, attachment, pendingFile, gifSlug), `OutboxEntry` (các trường theo data-model.md) — đều immutable, `copyWith`, `toJson`/`fromJson` (dùng lại `toJson/fromJson` của `ContactRef`, `LocationRef`, `Attachment`); mục đọc lên ở `sending` được chuẩn hoá về `queued`
- [X] T010 [P] Tạo `chat_frontend/lib/data/outbox/outbox_blob_store.dart`: `OutboxBlobStore` — `put(key, Uint8List)`, `get(key)`, `delete(key)`; Hive `LazyBox` `message_outbox_blobs_<userId>` (mã hoá bằng khoá lấy như `LocalCacheService`); ghi lỗi → giữ trong `Map` RAM; bản in-memory cho test
- [X] T011 Tạo `chat_frontend/lib/data/outbox/outbox_store.dart`: interface `OutboxStore` (`loadAll()`, `put(entry)`, `delete(clientMessageId)`, `nextSequence()`), `HiveOutboxStore` (box `message_outbox_<userId>`, JSON string, key = clientMessageId, sequence counter lưu key riêng), `InMemoryOutboxStore`; `OutboxStorage` + `outboxStorageProvider` mở store/blob theo userId và `deleteAccount(userId)` (xoá 2 box khỏi đĩa). Dùng fallback in-memory khi `FLUTTER_TEST` như `LocalCacheService`
- [X] T012 [P] Test `chat_frontend/test/data/outbox/outbox_entry_test.dart`: JSON round-trip đủ payload (reply, location, mentions, attachment, pendingFile, gifSlug); `sending` đọc lên thành `queued`
- [X] T013 [P] (gộp vào `outbox_entry_test.dart`) Test `chat_frontend/test/data/outbox/outbox_store_test.dart` với `InMemoryOutboxStore`: put/loadAll giữ nguyên, `nextSequence` tăng đơn điệu, delete

### Frontend — thứ tự hiển thị dùng chung

- [X] T014 [P] Tạo `chat_frontend/lib/features/chat/state/message_timeline_order.dart`: `int compareTimelineOrder(ChatMessage a, ChatMessage b)` — tin `sent` trước tin chưa gửi; cùng loại so `ts`; hoà so `clientMessageId ?? id` (FR-028)
- [X] T015 [P] Test `chat_frontend/test/features/chat/state/message_timeline_order_test.dart`: tin chờ có ts cũ hơn tin đã gửi vẫn nằm sau; hai tin chờ theo ts; hai tin đã gửi theo ts

**Checkpoint**: backend biên dịch; lớp lưu trữ + comparator có test xanh.

---

## Phase 3: User Story 1 — Gửi lúc mạng chập chờn, tin tự tới nơi (P1) 🎯 MVP

**Goal**: tin chữ/sticker/danh thiếp/vị trí/trả lời/nhắc tên đi qua hàng đợi, tự gửi lại lỗi tạm thời theo thứ tự.

**Independent Test**: tắt mạng, gửi 3 tin, bật mạng → tới đúng thứ tự, không trùng, không bấm gì (quickstart #1, #11).

### Tests

- [X] T016 [P] [US1] Test `chat_frontend/test/features/chat/outbox/send_failure_classifier_test.dart`: `TimeoutException`, `SocketException`/`http.ClientException`, `ApiException` 0/401/408/429/500/503 → tạm thời; 400/403/404/409/413 → vĩnh viễn giữ `message` server; exception lạ → tạm thời
- [X] T017 [P] [US1] Test `chat_frontend/test/features/chat/outbox/outbox_retry_policy_test.dart`: delay lần 1≈2s, lần 2≈4s, trần 60s, jitter trong ±20% (Random seed cố định); `isExpired` đúng mốc 24h
- [X] T018 [US1] Test `chat_frontend/test/features/chat/outbox/message_outbox_test.dart` (fake_async, `InMemoryOutboxStore`, dispatcher giả): (a) enqueue 3 mục → gửi tuần tự đúng sequence; (b) mục 1 lỗi tạm thời → mục 2 KHÔNG gửi trước khi mục 1 xong; (c) trigger `retryNow` bỏ qua backoff; (d) lỗi vĩnh viễn → `failed`, mục sau vẫn gửi; (e) quá 24h → `failed` `EXPIRED`; (f) khởi động với mục `sending` trong store → gửi lại; (g) hai hội thoại không chặn nhau; (h) accountId null → không gửi gì; (i) delivered → mục bị xoá và `deliveries` phát đúng clientMessageId

### Implementation

- [X] T019 [P] [US1] Tạo `chat_frontend/lib/features/chat/outbox/send_failure_classifier.dart`: `enum SendFailureKind {transient, permanent}`, `SendFailure(kind, code, userMessage)`, `SendFailure classifySendFailure(Object error)` theo research R4; thông báo tiếng Việt mặc định cho lỗi không có message
- [X] T020 [P] [US1] Tạo `chat_frontend/lib/features/chat/outbox/outbox_retry_policy.dart`: hằng `initialDelay = 2s`, `maxDelay = 60s`, `jitterRatio = 0.2`, `retryWindow = 24h`; `Duration delayForAttempt(int attempt)`, `bool isExpired(OutboxEntry, DateTime now)`; nhận `Random` qua constructor để test
- [X] T021 [US1] Tạo `chat_frontend/lib/features/chat/outbox/outbox_dispatcher.dart`: `OutboxDispatcher` nhận `MessageRepository`, `RoomRepository`, `MyDocumentsRepository`; `Future<ChatMessage> send(OutboxEntry entry)` gọi `sendDm` / `sendRoomMessage` (kèm `mentionedUserIds`, `mentionsAll`) / `myDocuments.sendMessage` với `clientId: entry.clientMessageId` và ĐỦ payload (text, reply, attachment, sticker, contact, location). Thêm tham số `location` vào `RoomRepository.sendRoomMessage` / `MyDocumentsRepository.sendMessage` nếu còn thiếu (kiểm `chat_frontend/lib/data/room_repository.dart`, `chat_frontend/lib/data/my_documents_repository.dart`). Phần tệp/GIF để trống cho US3
- [X] T022 [US1] Tạo `chat_frontend/lib/features/chat/outbox/message_outbox.dart`: `NotifierProvider<MessageOutbox, OutboxSnapshot>` keepAlive, `ref.watch(currentAccountIdProvider)` → mở store theo userId (null → snapshot rỗng, dừng timer); `enqueue(OutboxDraft)` (sinh `clientMessageId` dạng `c_<epochMs>_<random base36>` ≤ 64 ký tự, sequence, lưu, chạy vòng); vòng gửi theo `conversationKey` (một `Future` đang chạy mỗi hội thoại; lấy mục chờ sequence nhỏ nhất; `waiting` chưa tới `nextAttemptAt` → hẹn `Timer` và dừng hội thoại đó); xử lý kết quả: thành công → `messageRepository.replaceTempMessage(chatId, clientMessageId, msg.copyWith(status: sent))`, xoá mục, phát `deliveries`, `conversationsProvider.notifier.triggerBackgroundSync()`; lỗi → classifier + retry policy; khi nạp: đánh dấu `EXPIRED`; `retryNow()` public; `ref.onDispose` huỷ timer/subscription; log `DiagLog.log('[OUTBOX] …')` không nội dung (FR-029)
- [X] T023 [US1] Trong `message_outbox.dart` nối trigger (FR-007): `DeviceNetworkStatus().changes` (qua provider nếu có, không thì khởi tạo), `AppLifecycleListener(onResume: retryNow)`, và `centrifugoServiceProvider` state chuyển `connected` → `retryNow()`. Kiểm tên provider/stream thực tế trong `chat_frontend/lib/services/centrifugo_service.dart` và `connection_monitor.dart` trước khi dùng
- [X] T024 [P] [US1] Tạo `chat_frontend/lib/features/chat/outbox/outbox_message_mapper.dart`: `ChatMessage toPendingChatMessage(OutboxEntry entry, String myUserId)` — `id = clientMessageId`, `clientMessageId`, `from = myUserId`, `to = target.conversationId`, `ts = windowStartedAt`, `status` theo data-model, `contentType` suy như `_sendChatMessage` cũ, `replyTo`, `mentionedUserIds`, `mentionsAll`, `attachment` (nếu đã upload) hoặc `Attachment` tạm với `url: ''`, `mime/size/name/width/height` từ `pendingFile`; sticker placeholder như code cũ
- [X] T025 [US1] `chat_frontend/lib/features/chat/chat_screen.dart`: viết lại `_sendChatMessage` thành dựng `OutboxDraft` (target từ `_isSelfStore`/`_isRoom`/DM, `chatId: widget.peerId`) → `await ref.read(messageOutboxProvider.notifier).enqueue(...)` → `_followNewMessage(fromMe: true)`; giữ nguyên chữ ký tham số; không còn `try/catch` gọi API, không ghi cache tin tạm. Đổi kiểu trả về thành `Future<void>` (không caller nào dùng giá trị)
- [X] T026 [US1] `chat_screen.dart`: đồng bộ tin chưa gửi vào `_messages` — `ref.listen(messageOutboxProvider, …)` lấy `entriesFor(target)`, map bằng `toPendingChatMessage`, upsert theo `clientMessageId` và gỡ các bản tạm không còn trong hàng đợi (trừ bản đã được thay bằng tin thật); subscribe `deliveries` trong `initState` (huỷ ở `dispose`) → thay bản tạm bằng tin thật theo luật hiện có (index theo `clientMessageId`, `_seenIds`). Gọi đồng bộ này một lần sau khi nạp cache/lịch sử
- [X] T027 [US1] `chat_screen.dart`: thay mọi `_messages.sort((a, b) => a.ts.compareTo(b.ts))` bằng `_messages.sort(compareTimelineOrder)` (kiểm bằng grep còn 0 chỗ cũ); `_mergePreservingOptimistic` và nhánh realtime (`~dòng 1747`) giữ tin chưa gửi ở cuối
- [X] T028 [US1] `chat_screen.dart`: khi nạp cache hội thoại, lọc tin có `status != sent`: tin nào không có trong hàng đợi thì gọi `messageOutbox.adoptLegacyUnsent(target, chatId, m)` (implement trong `message_outbox.dart`: nhận vào ở `failed` nếu là text/sticker/contact/location/attachment có id, ngược lại trả false) và xoá bản đó khỏi cache (`LocalCacheService.removeMessages` hoặc tương đương đang có)
- [X] T029 [US1] Khởi động hàng đợi sớm: `ref.read(messageOutboxProvider)` ở widget gốc sau đăng nhập (tìm chỗ đang khởi tạo `globalChatListener` trong `chat_frontend/lib/features/chat/global_chat_listener.dart` hoặc `main.dart`) để tin chờ gửi được cả khi chưa mở hội thoại
- [X] T030 [US1] `chat_frontend/lib/data/auth_repository.dart` `logout()`: đọc userId từ `_storage` trước `_storage.clear()` rồi `await _ref.read(outboxStorageProvider).deleteAccount(userId)` trong `try/catch` riêng (FR-005)

**Checkpoint**: US1 chạy độc lập — tin không tệp đi qua hàng đợi, tự gửi lại, giữ thứ tự.

---

## Phase 4: User Story 2 — Tin lỗi có Gửi lại / Xoá, không kẹt (P1)

**Goal**: tin lỗi/đang chờ có hành động rõ ràng; Gửi lại giữ đủ dữ liệu.

**Independent Test**: quickstart #2, #3, #4, #5.

### Tests

- [X] T031 [US2] Bổ sung `chat_frontend/test/features/chat/outbox/message_outbox_test.dart`: (a) `retry` mục failed → attempts=0, `windowStartedAt` mới, sequence mới lớn nhất, payload giữ nguyên location/mentions/reply; (b) `retry` mục không failed → không đổi; (c) `discard` mục queued/failed → xoá mục + blob, không gửi; (d) `discard` khi đang sending mà server trả thành công → vẫn phát delivery; lỗi → xoá; (e) `adoptLegacyUnsent` text → failed, attachment không id → false

### Implementation

- [X] T032 [US2] `chat_frontend/lib/features/chat/outbox/message_outbox.dart`: implement `retry(clientMessageId)` và `discard(clientMessageId)` (cờ `cancelRequested` cho mục đang gửi) theo contract client-outbox-api.md
- [X] T033 [P] [US2] Tạo `chat_frontend/lib/features/chat/outbox/unsent_message_actions.dart`: `Future<void> showUnsentMessageActions(BuildContext, {required ChatMessage message, required VoidCallback onRetry, required VoidCallback onDiscard})` — bottom sheet (mobile) / menu (desktop) theo style các sheet hiện có; tin `failed`: dòng lý do (nếu có) + "Gửi lại" + "Xoá"; tin `sending`: chỉ "Xoá" ("Huỷ gửi"). Lấy `failureMessage` qua tham số `reason`
- [X] T034 [US2] `chat_frontend/lib/features/chat/widgets/message_bubble.dart`: nút lỗi và chạm vào bong bóng khi `status == failed` gọi `onRetry` hiện có (đổi tên tham số thành `onUnsentActions` nếu cần, cập nhật caller); `buildReadReceipt` giữ chữ "Đang gửi..." / "Gửi lỗi"
- [X] T035 [US2] `chat_frontend/lib/features/chat/chat_screen.dart`: xoá `_retrySend`; truyền callback mở `showUnsentMessageActions` (onRetry → `messageOutbox.retry`, onDiscard → `messageOutbox.discard`, reason từ entry); ở chỗ mở context menu / long-press tin nhắn, nếu `m.status != MessageStatus.sent` thì mở `showUnsentMessageActions` thay cho menu đầy đủ (không thu hồi/chuyển tiếp/ghim/cảm xúc)
- [X] T036 [US2] Test widget `chat_frontend/test/features/chat/outbox/unsent_message_actions_test.dart`: tin failed hiện "Gửi lại" + "Xoá" + lý do, bấm gọi đúng callback; tin sending chỉ có "Xoá"

**Checkpoint**: US1 + US2 là MVP đầy đủ cho tin không có tệp.

---

## Phase 5: User Story 3 — Ảnh, tệp giữ trên bong bóng để gửi lại (P2)

**Goal**: ảnh/tệp/dán/thả/GIF hiện bong bóng ngay, upload trong hàng đợi, gửi lại không chọn lại tệp.

**Independent Test**: quickstart #6, #7, #10.

### Tests

- [X] T037 [US3] Bổ sung `message_outbox_test.dart`: (a) enqueue kèm file → blob được lưu trước khi `enqueue` trả về; (b) upload thành công nhưng gửi lỗi tạm thời → lần thử sau KHÔNG upload lại (FR-022); (c) blob thiếu → `failed` `LOCAL_FILE_MISSING`; (d) delivered → blob bị xoá; (e) `uploadProgress` cập nhật rồi bị gỡ khi xong; (f) mục gifSlug → gọi import 1 lần, lưu attachment

### Implementation

- [X] T038 [US3] `chat_frontend/lib/features/chat/outbox/outbox_dispatcher.dart`: nhận thêm `AttachmentRepository`, `GifRepository`, `OutboxBlobStore`; trước khi gửi: `gifSlug` → `importGif` ; `pendingFile` → đọc blob (thiếu → ném lỗi `LOCAL_FILE_MISSING` vĩnh viễn) → `attachmentRepository.upload(bytes, filename, durationMs, onProgress)`; trả attachment qua callback `onAttachmentReady(entry, attachment)` để outbox lưu vào mục trước bước gửi tin
- [X] T039 [US3] `message_outbox.dart`: `enqueue` với `PendingFileDraft` ghi blob trước khi lưu mục; lưu attachment vào mục khi upload xong; cập nhật `uploadProgress` trong snapshot (throttle ≥ 5% hoặc 100ms để không rebuild dày); xoá blob khi delivered/discard; `previewBytesOf`
- [X] T040 [US3] Bổ sung `send_failure_classifier.dart`: lỗi PUT presign (status từ `attachment_repository.dart`) — 403/400 chữ ký hết hạn → tạm thời; `LOCAL_FILE_MISSING` → vĩnh viễn "Không còn tệp trên máy — hãy chọn lại tệp"; cập nhật test T016
- [X] T041 [US3] `chat_frontend/lib/features/chat/chat_screen.dart`: đổi các luồng `_pickAndSendImage` (~2300), `_pickAndSendFile` (~2343), `_sendDroppedFile` (~2398), tệp dán trong `_send` (~2835), `_sendGifDirectly` (~2803) → không upload trực tiếp nữa mà enqueue `OutboxDraft` với `PendingFileDraft(bytes đã prepareImageForSend, name, mime, width, height)` hoặc `gifSlug`; tệp dán giữ luật tệp đầu kèm caption + reply; bỏ `_uploadingFileName`/`_uploadProgress` ở các luồng này (giữ nếu còn nơi khác dùng, kiểm grep). Mime suy bằng hàm sẵn có của `AttachmentRepository` (tách thành method public nếu đang private)
- [X] T042 [US3] Tạo widget xem trước trong `chat_frontend/lib/features/chat/outbox/unsent_message_actions.dart` (hoặc file `pending_attachment_preview.dart` cùng thư mục): `PendingAttachmentPreview(clientMessageId, pendingFile)` — ảnh: `FutureBuilder(previewBytesOf)` → `Image.memory` giữ tỉ lệ width/height; tệp: icon + tên + dung lượng; phủ vòng tiến trình từ `messageOutboxProvider.select(uploadProgress[id])`
- [X] T043 [US3] `chat_frontend/lib/features/chat/widgets/message_bubble.dart` + `chat_screen.dart`: khi tin chưa gửi có tệp chưa upload (`attachment.url` rỗng), bong bóng render `PendingAttachmentPreview` thay cho widget ảnh/tệp mạng; tin đã gửi không đổi đường render

**Checkpoint**: mọi luồng gửi trong khung chat đi qua hàng đợi.

---

## Phase 6: User Story 4 — Server không bao giờ tạo tin trùng (P2)

**Goal**: xác nhận bằng test những gì Foundational đã làm.

**Independent Test**: bắn đồng thời nhiều request cùng mã tin → 1 tin, 1 sự kiện.

- [X] T044 [P] [US4] Tạo `chat-backend/src/test/java/com/example/chat/chat/message/MessageIdempotencyIT.java` (`@SpringBootTest` + Testcontainers theo mẫu `DmControllerIT`): `@Nested` "Gửi đồng thời" — 20 luồng gọi `DmService.send(alice, bob, req cùng clientMessageId).block()` qua `ExecutorService` + `CountDownLatch` → `messageRepo` đúng 1 tin có mã đó, mọi kết quả cùng `id`; tương tự cho `RoomMessageService.send`; `@Nested` "Hai người gửi trùng mã" → 2 tin. `@DisplayName` tiếng Việt, comment `// FR-023`
- [X] T045 [P] [US4] (gộp vào `MessageIdempotencyIT` — nhóm Replay/Validation) Bổ sung `chat-backend/src/test/java/com/example/chat/chat/dm/DmControllerIT.java` (`@Nested` Happy): "Gửi lại cùng clientMessageId → không publish lại lên kênh chat" — gửi 2 lần, `verify(centrifugoClient, times(1)).publish(eq(expectedChannel), any())` (xử lý outbox dispatch như test publish hiện có); "clientMessageId dài 65 ký tự → 400 VALIDATION_FAILED". Comment `// FR-024`
- [X] T046 [P] [US4] (gộp vào `MessageIdempotencyIT`) Bổ sung `chat-backend/src/test/java/com/example/chat/chat/room/RoomMessageControllerIT.java`: gửi lại cùng mã → 200 cùng id, chỉ 1 tin, publish kênh room đúng 1 lần
- [X] T047 [US4] (gộp vào `MessageIdempotencyIT` — replay My Documents) Test My Documents replay: tìm IT sẵn có của `/api/me/documents/messages` (`grep -rl "me/documents/messages" chat-backend/src/test`) và bổ sung "Gửi lại cùng mã → không ghi thêm mục dung lượng, dung lượng dùng không đổi"
- [X] T048 [US4] Chạy `cd chat-backend && ./mvnw test -Dtest='MessageIdempotencyIT,DmControllerIT,RoomMessageControllerIT,MyDocuments*IT'` xanh

---

## Phase 7: Polish & Cross-Cutting

- [X] T049 [P] Cập nhật `docs-app-chat/api.md` mục POST gửi tin DM/room: đoạn "Chống trùng theo clientMessageId" tóm tắt contract `send-message-idempotency.md` (≤ 64 ký tự, 7 ngày, replay không side-effect)
- [X] T050 `cd chat_frontend && dart format lib test && flutter analyze lib/features/chat/outbox lib/data/outbox lib/features/chat/chat_screen.dart lib/features/chat/widgets/message_bubble.dart` sạch lỗi mới
- [X] T051 `cd chat_frontend && flutter test` — so danh sách test fail với baseline T001; không có test mới đỏ. Sửa các test cũ vỡ do `_retrySend`/`onRetry`/`_sendChatMessage` đổi hành vi (tìm bằng grep `onRetry`, `MessageStatus.failed` trong `test/`)
- [X] T052 `cd chat-backend && ./mvnw test` toàn bộ xanh
- [X] T053 Đánh dấu task hoàn thành trong file này; ghi memory trạng thái feature 033 (chưa smoke tay các kịch bản quickstart)

---

## Dependencies & Execution Order

- Phase 1 → Phase 2 (T002→T003→T005; T004/T006/T007 sau T003; T009→T011; T010 song song T009) → Phase 3.
- US1 (Phase 3) phụ thuộc Foundational. US2 phụ thuộc US1 (T022, T026). US3 phụ thuộc US1 (T021, T022, T025). US4 chỉ phụ thuộc Foundational backend — chạy song song với US1–US3 được.
- Trong `chat_screen.dart` các task T025–T028, T035, T041, T043 sửa cùng file → làm tuần tự.

## Parallel Example

```text
# Foundational
T004 DmDtos @Size   |  T006 RoomMessageService  |  T007 MyDocumentsMessageService
T009 outbox_entry   |  T010 outbox_blob_store   |  T014 message_timeline_order
# US1
T016 classifier test | T017 retry policy test | T019 classifier | T020 retry policy | T024 mapper
# US4 (song song với US1–US3)
T044 MessageIdempotencyIT | T045 DmControllerIT | T046 RoomMessageControllerIT
```

## Implementation Strategy

1. Foundational (server chặn trùng trước) → US1 → US2 = MVP: tin chữ không còn lỗi vặt/kẹt, có Gửi lại/Xoá.
2. US3: đưa ảnh/tệp vào hàng đợi.
3. US4: khoá hành vi server bằng IT.
4. Polish: docs, format, toàn bộ test.

## Notes

- Không đổi hình dạng API — deploy backend trước hay sau frontend đều được; backend nên lên trước để tự gửi lại không sinh push trùng trên server cũ.
- Tổng: 53 task.
