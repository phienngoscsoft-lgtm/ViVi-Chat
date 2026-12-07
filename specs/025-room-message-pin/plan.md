# Implementation Plan: Ghim tin nhắn trong nhóm

**Branch**: `025-room-message-pin` | **Date**: 2026-07-29 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/025-room-message-pin/spec.md`

## Summary

Ghim tin nhắn hiện chỉ chạy cho hội thoại 1-1; trong nhóm backend chặn cứng ở tầng resolve kênh realtime, còn frontend cố ý bỏ qua pin ở nhánh nhóm — nhưng menu vẫn hiện nút "Ghim tin nhắn", nên người dùng bấm vào là gặp lỗi.

Cách tiếp cận: **mở đường dữ liệu, không dựng lại tính năng**. Khảo sát cho thấy phần realtime và phần render banner của frontend đã trung lập với loại hội thoại — chúng chạy được cho nhóm mà không cần sửa. Vì vậy công việc thu về bốn nhóm:

1. **Backend gỡ chặn** — cho `resolveChannel` chấp nhận hội thoại nhóm và trả kênh `chat:room:{id}`.
2. **Backend thêm một endpoint đọc** — `GET /api/rooms/{roomId}/pins` trả danh sách ghim + dấu vết ghim theo cửa sổ thời gian.
3. **Frontend nạp dữ liệu** — bootstrap nhóm gọi thêm danh sách ghim và merge vào state chung đã có.
4. **Frontend sửa nhãn tên người** — chỗ duy nhất logic DM không bê thẳng sang nhóm được (xem Constraints).

Không có migration. Không có bảng mới. Không có state/notifier mới ở frontend.

## Technical Context

**Language/Version**: Java 17 (backend) · Dart 3.x / Flutter 3.11+ (frontend)

**Primary Dependencies**: Spring Boot 3.3.5, Flyway, PostgreSQL · Riverpod, go_router, `package:http`, package `centrifuge`

**Storage**: PostgreSQL — bảng `message_pins`, `message_pin_events`, `conversations`, `conversation_members` **đều đã tồn tại và dùng nguyên trạng**

**Realtime**: Centrifugo v6, kênh `chat:room:{conversationId}` (đã có), phát qua outbox sau commit

**Testing**: JUnit 5 + MockMvc + AssertJ + Testcontainers Postgres (`PinControllerIT`) · `flutter test` + mocktail

**Target Platform**: Web (Chrome), Android, iOS, desktop — cùng một codebase Flutter

**Project Type**: Web application (backend Spring Boot + frontend Flutter) — kiến trúc 3 thành phần sẵn có

**Performance Goals**: banner ghim hiển thị < 2s khi mở nhóm (SC-003, SC-010); thành viên khác thấy thay đổi < 2s (SC-002)

**Constraints**:
- **Không phá contract của client đã cài**: `GET /api/rooms/{roomId}/messages` giữ nguyên kiểu phản hồi mảng (research R4)
- **Không hồi quy DM**: FR-024 / SC-007 là hàng rào cứng cho thay đổi dùng chung ở R3
- **`_displayName` là tên nhóm khi ở nhóm**: mọi chỗ hiện đang dùng nó làm tên người phải được resolve lại (research R6)
- Giới hạn 30 thao tác ghim/phút áp trên endpoint dùng chung nên có hiệu lực cho cả DM (research R5)

**Scale/Scope**: 2 file backend chính (`PinService`, `PinController`) + 1 file IT; 3 file frontend chính (`room_repository`, `chat_screen`, và điểm gọi API); trần 50 tin ghim trả về mỗi nhóm

## Constitution Check

*GATE: Phải pass trước Phase 0. Đã re-check sau Phase 1 design.*

| Nguyên tắc | Đánh giá | Ghi chú |
|---|---|---|
| **I. Code dễ đọc** | ✅ PASS | Ngưỡng 30 thao tác/phút và trần 50 mục đưa lên hằng số có tên, không rải magic number. `resolveChannel` giữ dạng early-return, không thêm cấp lồng. |
| **II. Module theo nghiệp vụ** | ✅ PASS | Backend: thay đổi nằm trong `chat/pin/` (nghiệp vụ pin), quyền truy cập nhóm mượn `RoomAccessGuard` sẵn có của `chat/room/`. Controller chỉ nhận HTTP + gọi service. Frontend: hàm gọi API đặt ở `data/room_repository.dart`, widget không gọi `http` trực tiếp. |
| **III. Dễ mở rộng** | ✅ PASS | Mở rộng bằng nhánh mới trong hàm resolve kênh, không sửa logic `setPin` đang chạy đúng. Rate limit cấu hình qua annotation, không hard-code trong service. |
| **IV. Không over-engineer** | ✅ PASS | Không tạo `RoomPinService` song song, không tạo model/notifier mới ở frontend. Ngược lại còn **giảm** nhân bản: gộp hai đường dựng payload thành một (R3). |
| **V. Bảo mật** | ✅ PASS | Không secret mới. Quyền kiểm ở cả hai đường (toggle và list). Không log nội dung tin nhắn — `messagePreview` chỉ nằm trong payload trả về client đã có quyền, không đẩy vào log. |
| **VI. Test ở biên (NON-NEGOTIABLE)** | ✅ PASS | Endpoint mới `GET /api/rooms/{roomId}/pins` có happy path + error path (403). Toggle cho nhóm có happy path + 403 + idempotent + rate limit. `@Nested` + `@DisplayName` tiếng Việt + trace `// FR-xxx` theo research R10. |
| **VII. Vietnamese-first** | ✅ PASS | Spec artifact, `@DisplayName`, comment "vì sao" đều tiếng Việt; định danh code tiếng Anh. |

**Kết quả**: PASS, không có violation → **Complexity Tracking để trống**.

Một điểm cần nêu minh bạch (không phải violation): R3 chạm vào đường dựng payload mà DM đang dùng. Đây là lựa chọn có chủ đích để tuân Nguyên tắc IV (không nhân bản logic) thay vì tuân máy móc "đừng động vào code cũ" — và được rào bằng SC-007. Nếu test hồi quy DM đỏ và không sửa được nhanh, phương án lùi là giới hạn `buildPayload` cho riêng nhóm (đã ghi trong research R3 như phương án đã loại).

## Project Structure

### Documentation (this feature)

```text
specs/025-room-message-pin/
├── plan.md              # File này
├── spec.md              # Đầu vào
├── research.md          # Phase 0 — R1..R10
├── data-model.md        # Phase 1 — không migration
├── quickstart.md        # Phase 1 — smoke test 5 nhóm kịch bản
├── contracts/
│   └── room-pin-api.yaml
├── checklists/
│   └── requirements.md
└── tasks.md             # Phase 2 — do /speckit-tasks tạo, KHÔNG phải plan này
```

### Source Code (repository root)

```text
chat-backend/src/main/java/com/example/chat/
├── chat/pin/
│   ├── PinService.java              # SỬA — resolveChannel nhận room; thêm listPinsForRoom;
│   │                                #        dùng MessageService.buildPayload (R3)
│   ├── PinController.java           # SỬA — thêm GET /api/rooms/{roomId}/pins;
│   │                                #        thêm @RateLimit lên endpoint toggle (R5)
│   ├── PinDtos.java                 # SỬA — thêm record RoomPinsResponse{items, events}
│   ├── MessagePinRepository.java    # GIỮ NGUYÊN
│   └── MessagePinEventRepository.java # GIỮ NGUYÊN
├── chat/room/
│   └── RoomAccessGuard.java         # GIỮ NGUYÊN — tái sử dụng loadActiveRoom + verifyMembership
└── chat/message/
    └── MessageService.java          # GIỮ NGUYÊN — buildPayload dùng lại nguyên trạng

chat-backend/src/test/java/com/example/chat/chat/pin/
└── PinControllerIT.java             # SỬA — thêm @Nested "Ghim tin nhắn trong nhóm"

chat_frontend/lib/
├── data/
│   └── room_repository.dart         # SỬA — thêm listPinsRoom(roomId, {from, before})
└── features/chat/
    └── chat_screen.dart             # SỬA — bootstrap nhóm nạp pins; sửa nhãn tên
                                     #        người ở banner + chip (R6)
```

**Structure Decision**: Giữ nguyên cấu trúc feature-package sẵn có. Toàn bộ thay đổi backend nằm trong `chat/pin/` (đúng ranh giới nghiệp vụ), chỉ *mượn* `RoomAccessGuard` từ `chat/room/` để kiểm quyền — đây là quan hệ đọc một chiều `pin → room`, không tạo vòng phụ thuộc. Frontend giữ hướng `features → data → core`.

## Thiết kế chi tiết

### Backend

**B1. Gỡ chặn kênh** — `PinService.resolveChannel`: thêm nhánh trả `ChannelNames.room(conv.getId())` khi hội thoại là nhóm. Nhánh DM và thông báo lỗi cho các loại hội thoại khác giữ nguyên.

**B2. Đọc danh sách ghim của nhóm** — `PinService.listPinsForRoom(callerId, roomId, from, before)`:

1. `accessGuard.loadActiveRoom(roomId)` → 404 nếu nhóm không tồn tại/đã xoá
2. `accessGuard.verifyMembership(callerId, roomId)` → 403 (FR-009)
3. Lấy pin rows theo `pinnedAt DESC`, **cắt 50 mục đầu** (FR-008a)
4. Nạp message tương ứng, **bỏ qua mục trỏ tới tin không còn tồn tại** (FR-010)
5. Dựng payload qua `MessageService.buildPayload` (R3)
6. Lấy `events` qua `eventsInWindow(roomId, from, before)` — hàm này đã có sẵn, dùng cho DM
7. **Không** lọc theo `history_cleared_at` (FR-010a)

**B3. Endpoint** — `PinController.listForRoom`, đường dẫn `GET /api/rooms/{roomId}/pins`, params `from`/`before` tuỳ chọn.

**B4. Rate limit** — `@RateLimit(type = USER, capacity = 30, refillTokens = 30, refillSeconds = 60)` trên `setPin`. Ngưỡng đặt hằng số có tên trong `PinController`.

### Frontend

**F1. Repository** — `RoomRepository.listPinsRoom(roomId, {from, before})` trả cặp `(List<PinnedMessage>, List<PinEventEntry>)`, tái sử dụng model sẵn có.

**F2. Bootstrap nhóm** — nhánh `_isRoom` trong `_loadHistory` gọi song song `listRoomMessages` + `listPinsRoom` (đúng pattern nhánh DM đang dùng), rồi:

- merge tin ghim nằm ngoài trang lịch sử vào `_messages` (FR-019)
- `notifier.hydratePins(pins)` + `hydrateReactions`
- nạp `pinEvents` vào `_pinEvents` với khử trùng lặp theo `_seenPinEventIds` (FR-015)

Xoá comment "chưa support cho room ở phase này" khi làm xong.

**F3. Nhãn tên người (R6)** — điểm dễ sai nhất:

- `_buildPinnedItems`: `senderLabel` lấy từ `msg.senderName ?? _roomMembers[msg.from]?.displayName` khi ở nhóm, giữ `_displayName` cho DM
- Nhãn actor của chip dấu vết: tương tự, resolve `ev.actorId` qua `_roomMembers`

**F4. Phân trang** — khi tải trang lịch sử cũ hơn trong nhóm, gọi `listPinsRoom` với cửa sổ `[ts tin cũ nhất trang mới, ts tin cũ nhất trang trước)` để lấy dấu vết khoảng đó (FR-014).

**F5. Nhảy tới tin không có trong khung chat** — `onTapItem` khi không tìm thấy tin: hiện toast qua `AppToast.show` (FR-010b), không im lặng.

### Không cần đụng tới

- Parse sự kiện realtime (`centrifugo_service.dart`) — đã channel-agnostic
- Xử lý `ChatPinEvent` trong `chat_screen` — không rẽ nhánh theo loại hội thoại
- Render `PinnedMessageBanner` / `PinEventChip` — không rẽ nhánh theo loại hội thoại
- `message_context_menu.dart` — nút ghim đã hiện sẵn cho nhóm; sau khi backend hết chặn thì nó đúng luôn
- Endpoint `PUT /api/chat/messages/{id}/pin` phía frontend (`togglePin`) — dùng chung, không đổi

## Rủi ro và cách xử lý

| Rủi ro | Mức | Xử lý |
|---|---|---|
| Đổi đường dựng payload làm hồi quy DM (R3) | Trung bình | SC-007 + chạy full `PinControllerIT` trước khi đóng; phương án lùi đã ghi trong research |
| Tên nhóm lọt vào chỗ tên người (R6) | **Cao** — chắc chắn xảy ra nếu bê thẳng logic DM | F3 xử lý; quickstart mục 2.3 / 2.4 kiểm tay bắt buộc |
| Rate limit dùng chung ảnh hưởng DM (R5) | Thấp | Ngưỡng 30/phút cao hơn nhiều lần thao tác thật; ghi rõ trong contract |
| Nhóm nhiều tin ghim làm chậm mở nhóm | Thấp | Trần 50 mục (FR-008a) + SC-010 |

## Complexity Tracking

> Constitution Check PASS toàn bộ — không có violation cần biện minh. Bảng để trống có chủ đích.
