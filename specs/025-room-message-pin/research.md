# Research: Ghim tin nhắn trong nhóm

**Feature**: 025-room-message-pin | **Ngày**: 2026-07-29 | **Phase**: 0

Tài liệu này ghi các quyết định kỹ thuật trước khi thiết kế. Mỗi mục theo dạng: Quyết định — Lý do — Phương án đã loại.

## Hiện trạng đã khảo sát

| Thành phần | Trạng thái với nhóm | Vị trí |
|---|---|---|
| Toggle pin | **Chặn cứng** — `resolveChannel` chỉ chấp nhận `type = "dm"`, ném 400 `UNSUPPORTED` trước khi ghi DB | [PinService.java:216-221](../../chat-backend/src/main/java/com/example/chat/chat/pin/PinService.java#L216-L221) |
| List pins | Chỉ có `GET /api/chat/dm/{peerId}/pins` | [PinController.java:39](../../chat-backend/src/main/java/com/example/chat/chat/pin/PinController.java#L39) |
| Bảng dữ liệu | `message_pins` + `message_pin_events` đã khoá theo `conversation_id` — **không phân biệt dm/room** | [V3__message_pins.sql](../../chat-backend/src/main/resources/db/migration/V3__message_pins.sql) |
| History nhóm | Trả `List<MessagePayload>` thuần, **không** có `pinEvents` (DM trả `HistoryResponse{items, pinEvents, nextBefore, hasMore}`) | [RoomMessageController.java:46](../../chat-backend/src/main/java/com/example/chat/chat/room/RoomMessageController.java#L46) |
| Kênh realtime nhóm | `chat:room:{conversationId}` đã có và đang chạy | [ChannelNames.java:26](../../chat-backend/src/main/java/com/example/chat/chat/dm/ChannelNames.java#L26) |
| FE parse pin event | **Channel-agnostic** — `type == 'pin'` parse được từ bất kỳ kênh nào đang subscribe | [centrifugo_service.dart:1038](../../chat_frontend/lib/services/centrifugo_service.dart#L1038) |
| FE xử lý pin event | `case ChatPinEvent()` **không** rẽ nhánh theo `_isRoom` | [chat_screen.dart:1171](../../chat_frontend/lib/features/chat/chat_screen.dart#L1171) |
| FE render banner | `if (pinnedItems.isNotEmpty) PinnedMessageBanner(...)` — **không** rẽ nhánh theo `_isRoom` | [chat_screen.dart:2991](../../chat_frontend/lib/features/chat/chat_screen.dart#L2991) |
| FE bootstrap nhóm | Nhánh `_isRoom` **cố ý bỏ qua** pin, có comment ghi rõ | [chat_screen.dart:793-796](../../chat_frontend/lib/features/chat/chat_screen.dart#L793-L796) |

**Kết luận khảo sát**: phần realtime và phần render của frontend đã sẵn sàng cho nhóm mà không cần sửa. Thứ còn thiếu là **đường dữ liệu** (backend gỡ chặn + endpoint đọc, frontend nạp lúc bootstrap) và **cách hiển thị tên người** trong ngữ cảnh nhiều người (xem R6).

## R1 — Gỡ chặn ghim cho hội thoại nhóm

**Quyết định**: Mở rộng `PinService.resolveChannel` để trả `ChannelNames.room(conversationId)` khi hội thoại là nhóm; giữ nguyên nhánh DM. Không thêm cờ, không thêm tham số.

**Lý do**: `setPin` đã làm đúng mọi việc còn lại cho nhóm — resolve message → conversation, `ensureMember` (đúng luật "mọi thành viên đều ghim được", không phân biệt vai trò), upsert idempotent, ghi `message_pin_events`, publish qua outbox. Điểm chặn duy nhất là hàm resolve kênh. Đây đúng nghĩa "mở rộng bằng nhánh mới, không sửa logic cũ đang chạy đúng" (Nguyên tắc III).

**Phương án đã loại**:
- *Tách `RoomPinService` riêng*: nhân bản gần như toàn bộ `setPin` chỉ để đổi một chuỗi kênh — vi phạm Nguyên tắc IV (không nhân bản logic).
- *Truyền channel từ controller xuống*: đẩy khái niệm kênh realtime lên tầng HTTP, phá separation of concerns (Nguyên tắc II).

## R2 — Endpoint đọc danh sách ghim của nhóm

**Quyết định**: Thêm `GET /api/rooms/{roomId}/pins`, đặt method trong `PinController` (cùng scope nghiệp vụ pin), trả `{ items, events }`. Nhận 2 query param tuỳ chọn `from` / `before` (epoch millis) để lấy dấu vết ghim theo cửa sổ thời gian của trang lịch sử đang tải.

**Lý do**:
- Đường dẫn dưới `/api/rooms/{roomId}/...` nhất quán với `/api/rooms/{roomId}/messages` đã có.
- Đặt trong `PinController` giữ mọi thao tác pin trong một file — chính là lý do file này đã gom sẵn cả toggle lẫn list cho DM (xem javadoc của nó).
- Gộp `items` và `events` vào một phản hồi tránh thêm round-trip thứ ba khi mở nhóm.

**Phương án đã loại** (quan trọng — xem R4).

## R3 — Dựng nội dung tin cho danh sách ghim

**Quyết định**: Dùng `MessageService.buildPayload(...)` để dựng payload cho từng mục ghim, áp dụng cho **cả nhóm và DM** — thay cho đoạn dựng payload thủ công ~40 dòng hiện có trong `listPinsForDm`.

**Lý do**: Đoạn thủ công hiện tại thiếu hẳn nhiều loại nội dung mà `buildPayload` đã xử lý: sticker (truyền `null` kèm comment tự nhận là chưa làm), poll, lịch hẹn, vị trí, mentions, `senderName`. Trong nhóm những thứ này phổ biến hơn DM, và `senderName` là **bắt buộc** để banner hiển thị đúng người gửi khi có nhiều người. Duy trì hai đường dựng payload song song là đúng thứ Nguyên tắc IV cấm ("cùng một quy tắc lặp ở nhiều chỗ").

**Rủi ro & cách kiểm soát**: đây là thay đổi chạm vào đường DM đang chạy (mâu thuẫn nhẹ với "không sửa code cũ đang chạy đúng"). Payload DM sau thay đổi **giàu hơn** chứ không mất field nào — các field trước đây luôn `null` nay có giá trị thật. SC-007 (test pin DM phải xanh) là hàng rào; tasks phải chạy lại toàn bộ test pin DM trước khi coi là xong.

**Phương án đã loại**:
- *Nhóm dùng `buildPayload`, DM giữ code thủ công*: an toàn hơn nhưng để lại hai đường dựng payload vĩnh viễn, và giữ nguyên khiếm khuyết sticker/poll của DM.
- *Viết builder riêng cho pin list*: thêm một khái niệm thứ ba, không giải quyết gì.

## R4 — Dấu vết ghim trong lịch sử nhóm

**Quyết định**: **Không** đổi kiểu phản hồi của `GET /api/rooms/{roomId}/messages`. Dấu vết ghim (`events`) đi kèm phản hồi của `GET /api/rooms/{roomId}/pins` theo cửa sổ `from`/`before` mà client truyền vào.

**Lý do**: Đổi phản hồi lịch sử nhóm từ mảng thuần sang object bọc là **breaking change** với mọi bản app đã cài (Android/iOS build cũ vẫn parse mảng) — dự án này có bản chạy trên máy thật, không chỉ web deploy lại được. Đổi lấy một round-trip tiết kiệm là không đáng. Ngoài ra DM hiện **cũng đã gọi 2 request song song** khi mở hội thoại (`historyDm` + `listPinsDm`), nên nhóm gọi 2 request là *nhất quán* với kiến trúc hiện có chứ không phải thụt lùi.

**Phương án đã loại**:
- *Bọc phản hồi `/messages` thành `{items, pinEvents}` cho parity với DM*: sạch hơn về mặt mô hình nhưng phá contract của client cũ, và bắt buộc sửa `RoomMessageService.history` + test IT hiện có — rủi ro hồi quy cao hơn hẳn lợi ích.
- *Thêm query param `withPinEvents=true` đổi shape phản hồi theo param*: shape phụ thuộc param là API mập mờ, đi ngược Nguyên tắc I.
- *Chỉ nạp dấu vết cho trang đầu, bỏ qua khi cuộn lên*: không thoả FR-014.

## R5 — Chống spam ghim (FR-006a)

**Quyết định**: Gắn `@RateLimit(type = USER, capacity = 30, refillTokens = 30, refillSeconds = 60)` lên `PUT /api/chat/messages/{messageId}/pin`. Ngưỡng đặt thành hằng số có tên, không rải số trần trong annotation ở nhiều chỗ.

**Lý do**: Hạ tầng `@RateLimit` đã có sẵn và đang dùng cho gửi tin nhắn (60/phút). Áp ở tầng controller giữ service sạch khỏi mối bận tâm hạ tầng (Nguyên tắc II).

**Hệ quả cần nêu rõ**: endpoint này **dùng chung cho cả DM và nhóm**, nên giới hạn 30 thao tác/phút cũng có hiệu lực với DM. Đây là hệ quả chấp nhận được và nhất quán — không có lý do gì DM được spam ghim tự do. Ngưỡng 30/phút cao gấp nhiều lần thao tác thật của người dùng.

**Phương án đã loại**: *Tách endpoint pin riêng cho nhóm để chỉ giới hạn nhóm* — nhân đôi endpoint cho một khác biệt về ngưỡng, không đáng.

## R6 — Hiển thị tên người trong ngữ cảnh nhóm (điểm dễ sai nhất phía UI)

**Quyết định**: Sửa `_buildPinnedItems` và nhãn actor của chip dấu vết để resolve tên qua `_roomMembers` (và `message.senderName`) khi ở nhóm, thay vì `_displayName`.

**Lý do**: Cả hai chỗ hiện fallback về `_displayName` — với DM đó là **tên đối phương** (đúng), nhưng với nhóm `_displayName` là **tên nhóm** (sai hoàn toàn). Nếu bê nguyên sang nhóm, banner sẽ ghi tên nhóm ở vị trí người gửi và chip sẽ ghi "Nhóm ABC đã ghim một tin nhắn". Đây là lỗi hiển thị chắc chắn xảy ra chứ không phải rủi ro lý thuyết:

- Banner: [chat_screen.dart:2624-2626](../../chat_frontend/lib/features/chat/chat_screen.dart#L2624-L2626)
- Chip dấu vết: [chat_screen.dart:3045-3049](../../chat_frontend/lib/features/chat/chat_screen.dart#L3045-L3049)

Pattern resolve tên đã tồn tại sẵn trong cùng file (`m.senderName ?? _roomMembers[...]`, [chat_screen.dart:3247-3255](../../chat_frontend/lib/features/chat/chat_screen.dart#L3247-L3255)) → tái sử dụng, không phát minh cách mới.

**Phương án đã loại**: *Để backend trả sẵn tên người ghim trong pin event* — payload realtime phình thêm một field chỉ để tiết kiệm một lần tra map đã có sẵn ở client; và tên hiển thị đổi theo thời gian thì snapshot trong event lại thành dữ liệu cũ.

## R7 — Vị trí code phía frontend

**Quyết định**:
- Hàm gọi API danh sách ghim của nhóm đặt trong `data/room_repository.dart` (nơi đã gói mọi endpoint `/api/rooms/...`), tái sử dụng model `PinnedMessage` sẵn có.
- Không tạo state/notifier mới: dùng lại `chatInteractionsProvider` + `hydratePins` mà DM đang dùng.

**Lý do**: Hướng phụ thuộc `features → data → core` (Nguyên tắc II); model pin đã có nên không sinh model song song.

**Phương án đã loại**: *Thêm `listPinsRoom` vào `message_repository.dart`* — file đó gom endpoint `/api/chat/dm/...`; trộn đường dẫn room vào sẽ làm mờ ranh giới giữa hai repository.

## R8 — Không cần thay đổi cấu trúc dữ liệu

**Quyết định**: Không thêm migration.

**Lý do**: `message_pins` và `message_pin_events` đều khoá theo `conversation_id`; `conversation_members` (PK `conversation_id + user_id`) đã dùng chung cho cả DM lẫn nhóm. Toàn bộ ràng buộc cần thiết đã có. Trần 50 tin ghim trả về (FR-008a) là giới hạn ở tầng đọc, không phải ràng buộc dữ liệu.

## R9 — Ranh giới với thu hồi tin nhắn

**Ghi nhận**: `RecallService.resolveChannel` cũng chặn nhóm y hệt ([RecallService.java:181-186](../../chat-backend/src/main/java/com/example/chat/chat/recall/RecallService.java#L181-L186)) — thu hồi tin trong nhóm hiện **chưa hoạt động**. Vì vậy nhánh "thu hồi → tự bỏ ghim" không thể kích hoạt trong nhóm và **không thuộc phạm vi feature này** (đã ghi trong Out of Scope của spec).

**Cảnh báo cho tương lai**: khi nào mở thu hồi cho nhóm, phải xử lý cascade auto-unpin trong cùng feature đó, nếu không nhóm sẽ có tin đã thu hồi vẫn nằm trên banner ghim.

## R10 — Chiến lược test

**Quyết định**: Mở rộng `PinControllerIT` bằng một `@Nested` mới cho nhóm, không tạo file IT riêng.

**Lý do**: Nguyên tắc VI yêu cầu `@Nested` theo nhóm hành vi và `@DisplayName` tiếng Việt; đặt nhóm ngay cạnh DM trong cùng file giúp cây report thể hiện rõ "cùng một tính năng, hai loại hội thoại", đồng thời phơi bày ngay nếu hành vi hai bên lệch nhau.

**Phạm vi test tối thiểu** (trace tới spec):
- Ghim trong nhóm → 200 + banner state (FR-001)
- Thành viên B bỏ ghim tin do A ghim → 200 (FR-002)
- Người ngoài nhóm ghim → 403 (FR-004, SC-005)
- Người ngoài nhóm gọi list pins → 403 (FR-009, SC-005)
- Ghim lại tin đã ghim → không sinh bản ghi/dấu vết mới (FR-005, SC-006)
- List pins trả đúng thứ tự ghim mới nhất trước (FR-008)
- List pins cắt ở 50 mục khi vượt ngưỡng (FR-008a, SC-010)
- Vượt 30 thao tác/phút → bị từ chối (FR-006a, SC-009)
- Toàn bộ nested DM sẵn có vẫn xanh (FR-024, SC-007)
