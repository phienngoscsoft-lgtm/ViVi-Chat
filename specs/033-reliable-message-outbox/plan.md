# Implementation Plan: Gửi tin nhắn tin cậy kiểu Zalo (hàng đợi gửi)

**Branch**: `033-reliable-message-outbox` | **Date**: 2026-09-13 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/033-reliable-message-outbox/spec.md`

## Summary

Chuyển việc gửi tin từ "gọi API một lần trong `ChatScreen`" sang **hàng đợi gửi lưu bền phía client** (`MessageOutbox`, Hive theo tài khoản): mọi tin soạn trong khung chat (kể cả ảnh/tệp/GIF chưa upload) được lưu trước, hiện bong bóng ngay, rồi một vòng gửi tuần tự theo hội thoại tự upload + gửi, tự thử lại lỗi tạm thời với backoff và trigger mạng, đánh dấu lỗi vĩnh viễn kèm Gửi lại / Xoá. Phía server: chống trùng thật sự theo `(sender_id, client_message_id)` bằng advisory lock theo giao dịch, và **không phát lại side-effect** (realtime, push, notify, link preview, mục dung lượng) khi request là lần lặp.

## Technical Context

**Language/Version**: Java 17 (Spring Boot 3.3.5) · Dart 3.x / Flutter 3.11+

**Primary Dependencies**: Backend: Spring Data JPA + JdbcTemplate (NamedParameter), Flyway (không migration mới), Reactor `Mono` ở service gửi. Frontend: `flutter_riverpod`, `hive`/`hive_flutter` (đã có), `connectivity_plus` qua `DeviceNetworkStatus`, `package:http` qua `ApiClient`.

**Storage**: PostgreSQL bảng phân vùng `messages` (không đổi lược đồ) · Hive box `message_outbox_<userId>` + LazyBox `message_outbox_blobs_<userId>` (mới, client).

**Testing**: JUnit 5 + MockMvc + Testcontainers (`*IT`) · `flutter test` + `mocktail` + `fake_async`.

**Target Platform**: Android, iOS, Web, Windows, macOS (cùng một đường code; web dùng IndexedDB qua Hive).

**Project Type**: mobile/desktop/web app + REST backend.

**Performance Goals**: tin chờ bắt đầu gửi ≤ 5s sau khi có mạng (SC-002); enqueue (kể cả ghi bytes ảnh ≤ 50MB) không chặn UI > 1 frame với tin chữ; 50 mục chờ không làm khung chat giật.

**Constraints**: không đổi hình dạng API gửi tin (client cũ vẫn chạy); không log nội dung tin; không đổi thứ tự/hiển thị của tin đã gửi ở các màn khác; tự gửi lại chỉ khi app đang chạy.

**Scale/Scope**: 3 endpoint gửi, 1 màn chat (`chat_screen.dart` ~5.6k dòng — chỉ sửa luồng gửi và sort), ~8 file Dart mới, ~5 file Java sửa.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Nguyên tắc | Đánh giá | Ghi chú |
|------------|----------|---------|
| I. Code dễ đọc | ✅ | Tách engine thành classifier / retry policy / dispatcher / notifier nhỏ; hằng số backoff/hạn 24h/giới hạn blob có tên |
| II. Module theo nghiệp vụ | ✅ | Backend giữ trong `chat/message`, `chat/dm`, `chat/room`, `chat/mydocuments`. Frontend: lưu trữ ở `data/outbox/` (không import widget), engine + UI ở `features/chat/outbox/`; phụ thuộc một chiều `features → data/services → core` |
| III. Mở rộng / bảo trì | ✅ | Gửi tin trở nên idempotent end-to-end (đúng yêu cầu "idempotent ở chỗ cần"); thêm loại tin mới chỉ cần thêm field payload |
| IV. Không over-engineer | ✅ | Không migration, không bảng mới; interface `OutboxStore` có 2 impl thật (Hive + in-memory cho test). Không làm resumable upload, không tác vụ nền |
| V. Bảo mật | ✅ | Box outbox mã hoá bằng khoá Hive hiện có; log không chứa nội dung; hàng đợi gắn tài khoản, logout xoá |
| VI. Test ở biên | ✅ | IT cho 3 endpoint (replay không side-effect, đồng thời ≤ 1 tin, validation `clientMessageId` > 64) + unit test engine/classifier/order |
| VII. Vietnamese-first | ✅ | Spec/tài liệu/`@DisplayName`/thông báo lỗi tiếng Việt |

**Re-check sau Phase 1**: ✅ không phát sinh vi phạm. Rủi ro duy nhất cần lưu ý là sửa `chat_screen.dart` (file lớn, nhiều tính năng dựa vào `_messages`) — giảm thiểu bằng cách chỉ thay 3 điểm: hàm gửi, nguồn tin chưa gửi, comparator sort.

## Thiết kế

### Backend

1. `MessageRepositoryCustom/Impl.lockClientMessageId(senderId, clientMessageId)` → `SELECT pg_advisory_xact_lock(hashtextextended(:key, 0))`.
2. `MessageService.persist`: nếu có `clientMessageId` → lock → tìm tin trong 7 ngày → có thì trả `Persisted(existing, parent, replayed=true)` + `log.debug`.
3. `DmService.send`: tách `persistDmMessage` trả `Persisted` + payload; `replayed` → trả payload luôn, bỏ qua link preview / outbox event / `conversation.joined` / `message.notify`.
4. `RoomMessageService.send`: `replayed` → trả payload (có sender identity) và bỏ qua link preview / outbox / `notifyInvisibleMembers`.
5. `MyDocumentsMessageService.send`: `replayed` → bỏ qua `itemWriter.record` / link preview / outbox.
6. `DmDtos.SendMessageRequest.clientMessageId` thêm `@Size(max = 64)`.
7. `docs-app-chat/api.md`: mục "Chống trùng theo clientMessageId".

### Frontend

```
lib/data/outbox/
├── outbox_entry.dart          OutboxEntry, OutboxPayload, PendingFile, OutboxTarget, OutboxEntryState (+ JSON)
├── outbox_store.dart          OutboxStore (interface) · HiveOutboxStore · InMemoryOutboxStore · outboxStorageProvider/deleteAccount
└── outbox_blob_store.dart     lưu bytes theo clientMessageId (LazyBox, fallback RAM)

lib/features/chat/outbox/
├── send_failure_classifier.dart   exception → transient | permanent (+ lý do tiếng Việt)
├── outbox_retry_policy.dart       backoff, trần, jitter, hạn 24h
├── outbox_dispatcher.dart         gửi MỘT mục: import GIF / upload tệp → gọi repo đúng target → ChatMessage
├── message_outbox.dart            Notifier: nạp theo tài khoản, vòng gửi theo hội thoại, trigger, retry/discard/adopt, deliveries
├── outbox_message_mapper.dart     OutboxEntry → ChatMessage (sending/failed)
└── unsent_message_actions.dart    sheet Gửi lại / Xoá + widget xem trước ảnh cục bộ + tiến trình

lib/features/chat/state/message_timeline_order.dart   compareTimelineOrder (FR-028)
```

Sửa:
- `chat_screen.dart`: `_sendChatMessage` → `enqueue`; các luồng ảnh/tệp/dán/thả/GIF enqueue kèm bytes/slug; xoá `_retrySend`; lắng nghe `messageOutboxProvider` + `deliveries`; nạp cache lọc tin chưa gửi + `adoptLegacyUnsent`; thay các `_messages.sort` bằng `compareTimelineOrder`; chạm / menu tin chưa gửi mở `unsent_message_actions`.
- `message_bubble.dart`: nhận `pendingPreview` (bytes + tiến trình) cho tin chưa gửi; nút lỗi gọi callback mở Gửi lại/Xoá.
- `auth_repository.dart`: `logout()` gọi `outboxStorage.deleteAccount(userId)`.
- `main.dart` (hoặc nơi khởi tạo provider nền): `ref.read(messageOutboxProvider)` sớm để hàng đợi chạy cả khi chưa mở màn chat.

## Project Structure

### Documentation (this feature)

```text
specs/033-reliable-message-outbox/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── send-message-idempotency.md
│   └── client-outbox-api.md
├── checklists/requirements.md
└── tasks.md             # /speckit-tasks
```

### Source Code (repository root)

```text
chat-backend/src/main/java/com/example/chat/chat/
├── message/MessageService.java, MessageRepositoryCustom.java, MessageRepositoryImpl.java
├── dm/DmService.java, DmDtos.java
├── room/RoomMessageService.java
└── mydocuments/MyDocumentsMessageService.java
chat-backend/src/test/java/com/example/chat/chat/
├── message/MessageIdempotencyIT.java          (mới)
├── dm/DmControllerIT.java                     (bổ sung)
└── room/RoomMessageControllerIT.java          (bổ sung)

chat_frontend/lib/
├── data/outbox/                               (mới)
├── features/chat/outbox/                      (mới)
├── features/chat/state/message_timeline_order.dart (mới)
├── features/chat/chat_screen.dart
├── features/chat/widgets/message_bubble.dart
└── data/auth_repository.dart
chat_frontend/test/
├── data/outbox/outbox_store_test.dart
├── features/chat/outbox/send_failure_classifier_test.dart
├── features/chat/outbox/message_outbox_test.dart
└── features/chat/state/message_timeline_order_test.dart
```

**Structure Decision**: Theo cấu trúc sẵn có của repo — backend package theo nghiệp vụ, frontend `data/` + `features/chat/`. Hàng đợi là một module gần như độc lập: gỡ `features/chat/outbox` + `data/outbox` và khôi phục `_sendChatMessage` là quay về hành vi cũ.

## Complexity Tracking

Không có vi phạm constitution cần giải trình.
