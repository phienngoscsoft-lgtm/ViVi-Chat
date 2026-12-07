# Implementation Plan: Quyền & cấu hình nhóm

**Branch**: `029-room-permissions` | **Date**: 2026-08-02 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/029-room-permissions/spec.md`

## Summary

Bảy ô bật/tắt trong màn "Quản lý nhóm" hiện là biến `bool` cục bộ trong widget. Tính năng này cho chúng một chỗ lưu thật (`room_settings`, một hàng mỗi nhóm), một chỗ thực thi thật (mở rộng `RoomAccessGuard` thành cổng kiểm quyền dùng chung), và một đường đồng bộ thật (sự kiện outbox trên kênh nhóm).

Trọng tâm kỹ thuật không nằm ở việc lưu 7 giá trị boolean — phần đó tầm thường. Nó nằm ở hai chỗ:

1. **Gom kiểm quyền về một cổng.** Hôm nay logic "ai được làm gì trong nhóm" nằm rải ở sáu service với ba biến thể khác nhau (`RoomAccessGuard.verifyAdmin`, `AvatarService.requireAdmin` tự viết lại, và ba bản sao `verifyCreatorOrAdmin` ở Note/Poll/Appointment). Thêm cờ mà không gom trước sẽ thành chín chỗ. Cổng mới `verifyPermission(callerId, conversationId, permission)` là điểm duy nhất trả lời câu hỏi đó, và nó tự bỏ qua khi hội thoại là DM.

2. **Bịt mọi lối rò lịch sử.** FR-020 và FR-020a đòi giới hạn theo mốc tham gia phải kín ở bảy đường đọc khác nhau, không chỉ hàng tin. May mắn là các truy vấn lịch sử đã có sẵn một "sàn thời gian" cho `history_cleared_at`; mốc tham gia cắm vào đúng chỗ đó thay vì thành điều kiện lọc thứ hai.

## Technical Context

**Language/Version**: Java 17 (backend), Dart 3.x / Flutter 3.x (frontend)

**Primary Dependencies**: Spring Boot 3.3.5, Spring Data JPA, Flyway, `spring-security-crypto`; Riverpod, go_router, `package:http`, `centrifuge`

**Storage**: PostgreSQL 15/16 — bảng mới `room_settings` (migration V49), tái dùng `conversation_members.joined_at` và `conversations.type`

**Testing**: JUnit 5 + MockMvc + AssertJ + Testcontainers Postgres (hậu tố `IT`); `flutter test` + `mocktail`

**Target Platform**: Web (Chrome), Android, iOS, macOS, Windows — cùng một Flutter codebase

**Project Type**: Web application — backend Spring Boot + frontend Flutter, realtime qua Centrifugo

**Performance Goals**: Đọc cấu hình nằm trên đường nóng của mọi thao tác trong nhóm (gửi tin, ghim, tạo nội dung) — thêm không quá 1 truy vấn theo khoá chính cho mỗi thao tác. Giới hạn lịch sử không được thêm bảng vào kế hoạch truy vấn lịch sử: mốc chặn tính ở tầng service rồi truyền xuống như tham số.

**Constraints**: Cấu hình đổi phải tới thiết bị khác trong 5 giây (SC-003) qua kênh Centrifugo sẵn có, không thêm cơ chế đẩy mới. Nhóm đang chạy không được đổi hành vi (FR-002) — trừ ngoại lệ FR-010a đã ghi rõ.

**Scale/Scope**: Nhóm tối đa 100 thành viên (giới hạn hiện có ở `CreateRoomRequest`). Backend: 1 migration, 1 bảng, ~6 service phải sửa, 2 endpoint mới. Frontend: 1 model, 1 provider, ~6 điểm ẩn/hiện nút, 1 màn hình wire lại.

## Constitution Check

*GATE: phải qua trước Phase 0, kiểm lại sau Phase 1.*

| Nguyên tắc | Đánh giá | Ghi chú |
|---|---|---|
| **I. Code dễ đọc** | PASS | 7 cờ đặt tên theo hành động (`allowMemberEditProfile`…), không cờ nào tên phủ định. Enum `RoomPermission` thay cho chuỗi rời rạc — thoả "không magic string". |
| **II. Phân chia module** | PASS | Cấu hình sống trong `chat/room/settings/` (controller/service/repository/dto/entity riêng). Guard ở `chat/room/`. Frontend: model+repository ở `data/`, provider ở `features/chat/room/`. |
| **III. Dễ mở rộng** | PASS | Thêm cờ thứ 8 (đợt B: phê duyệt thành viên, link tham gia) = thêm một cột + một hằng enum, không sửa chỗ gọi. Guard nhận enum nên chỗ gọi không biết cờ được lưu ở đâu. |
| **IV. Không over-engineer** | PASS **có điều kiện** | Gom 3 bản sao `verifyCreatorOrAdmin` là bắt buộc theo chính nguyên tắc này ("cùng một quy tắc lặp ở 3 chỗ là tín hiệu cần tách"). KHÔNG tạo strategy/factory cho từng cờ — chỉ một enum và một `switch`. Xem [Complexity Tracking](#complexity-tracking). |
| **V. Bảo mật** | PASS | Không secret mới. Điểm cần giữ chặt: quyết định quyền chỉ ở server (FR-021), client ẩn nút chỉ là trải nghiệm. Không log nội dung tin nhắn khi từ chối. |
| **VI. Test ở biên (NON-NEGOTIABLE)** | PASS | 2 endpoint mới → integration test happy + error. Mỗi cờ cần ít nhất 1 test chứng minh nó CHẶN thật (không chỉ test lưu được giá trị). Giới hạn lịch sử cần test riêng cho từng lối rò ở FR-020/FR-020a. |
| **VII. Vietnamese-first** | PASS | `@DisplayName`, tài liệu, thông điệp lỗi bằng tiếng Việt; định danh code tiếng Anh. |

**Kết luận cổng (trước Phase 0)**: qua, không có vi phạm cần miễn trừ.

**Kiểm lại sau Phase 1**: vẫn qua. Thiết kế không sinh thêm abstraction nào ngoài một enum và một bảng; số file mới (5 backend + 2 frontend) tương xứng với 2 endpoint và 7 cờ. Hai điểm cần canh khi thực thi:

- Nguyên tắc IV dễ bị vi phạm ở chỗ gom `verifyCreatorOrAdmin`: gom là đúng, nhưng nếu trộn luôn vào enum quyền thì thành abstraction sai (xem QĐ-F trong research.md).
- Nguyên tắc VI đòi test chứng minh cờ **chặn thật**, không chỉ test lưu và đọc lại được giá trị. Bảy lối rò lịch sử mỗi lối một test — đây là phần dễ bị cắt bớt khi tasks phình.

## Project Structure

### Documentation (this feature)

```text
specs/029-room-permissions/
├── plan.md              # File này
├── research.md          # Phase 0 — quyết định kỹ thuật kèm phương án đã loại
├── data-model.md        # Phase 1 — bảng room_settings, mặc định, backfill
├── quickstart.md        # Phase 1 — cách chạy thử tay
├── contracts/
│   └── room-settings-api.yaml   # OpenAPI 2 endpoint mới
├── checklists/
│   └── requirements.md  # Đã có từ stage specify
└── tasks.md             # Phase 2 — do /speckit-tasks sinh, KHÔNG phải file này
```

### Source Code (repository root)

```text
chat-backend/src/main/
├── java/com/example/chat/
│   ├── chat/room/
│   │   ├── RoomAccessGuard.java              # SỬA — thêm verifyPermission()
│   │   ├── RoomPermission.java               # MỚI — enum 5 quyền + thông điệp từ chối
│   │   ├── RoomMessageService.java           # SỬA — chặn gửi tin, sàn lịch sử
│   │   └── settings/
│   │       ├── RoomSettingsController.java   # MỚI — GET/PUT /api/rooms/{id}/settings
│   │       ├── RoomSettingsService.java      # MỚI — đọc/ghi + publish + tin hệ thống
│   │       ├── RoomSettingsRepository.java   # MỚI
│   │       ├── RoomSettingsEntity.java       # MỚI
│   │       └── RoomSettingsDtos.java         # MỚI
│   ├── chat/pin/PinService.java              # SỬA — ensureMember → verifyPermission
│   ├── chat/note/NoteService.java            # SỬA — bỏ verifyCreatorOrAdmin nội bộ
│   ├── chat/poll/PollService.java            # SỬA — như trên
│   ├── chat/appointment/AppointmentService.java  # SỬA — như trên
│   ├── avatar/AvatarService.java             # SỬA — bỏ requireAdmin tự viết
│   ├── chat/message/MessageRepositoryImpl.java   # SỬA — sàn thời gian nhận tham số
│   ├── chat/conversation/ConversationSummaryRepository.java  # SỬA — sàn cho preview
│   └── common/realtime/RealtimeEvents.java   # SỬA — thêm sự kiện room.settings.updated
└── resources/db/migration/
    └── V49__room_settings.sql                # MỚI

chat_frontend/lib/
├── data/
│   ├── models/room_settings.dart             # MỚI
│   └── room_repository.dart                  # SỬA — 2 method mới
└── features/chat/room/
    ├── room_settings_provider.dart           # MỚI — Riverpod, nghe realtime
    └── widgets/room_manage_view.dart         # SỬA — bỏ bool cục bộ
```

**Structure Decision**: Giữ nguyên cấu trúc package-theo-nghiệp-vụ đang có. Cấu hình nhóm là một nghiệp vụ con của nhóm nên nằm ở `chat/room/settings/`, không tạo package top-level mới. Guard nằm lại `chat/room/` vì các package khác (pin, note, poll, appointment, avatar) đã import từ đó — thêm chỗ thứ hai sẽ tạo hai đường vào cùng một câu hỏi.

## Cách tiếp cận từng phần

### 1. Lưu cấu hình — bảng riêng, đọc khoan dung

Bảng `room_settings` 1-1 với `conversations`, chỉ tạo hàng cho nhóm. DM không có hàng và không bao giờ cần.

Điểm mấu chốt: **thiếu hàng nghĩa là mặc định**, không phải lỗi. Migration backfill hàng cho nhóm hiện có, nhưng đường đọc vẫn phải trả về bộ mặc định khi không thấy hàng. Lý do: nhóm tạo ra trong lúc đang triển khai, hoặc backfill lỡ sót, không được biến thành nhóm chết. Đây cũng là điều kiện để thao tác tạo nhóm giữ tính idempotent (Nguyên tắc III).

Chi tiết cột và giá trị mặc định: [data-model.md](data-model.md).

### 2. Thực thi — một cổng, một enum

```java
// RoomAccessGuard — chữ ký mới
public void verifyPermission(String callerId, String conversationId, RoomPermission permission)
```

Luật, theo đúng thứ tự:

1. Hội thoại không phải nhóm → trả về ngay (DM không có cấu hình — FR-004).
2. Không phải thành viên → 403 `NOT_A_MEMBER`.
3. Là admin (trưởng hoặc phó nhóm) → cho qua (FR-008).
4. Đọc cấu hình; cờ tương ứng bật → cho qua, tắt → 403 kèm thông điệp riêng của quyền đó (FR-023).

Vai trò đọc tại thời điểm gọi, nên FR-024 (bị hạ quyền giữa chừng) tự thoả mà không cần xử lý riêng.

Ba bản sao `verifyCreatorOrAdmin` ở Note/Poll/Appointment **không gộp vào enum này**. Chúng trả lời câu hỏi khác — "ai được sửa nội dung đã có" chứ không phải "ai được tạo nội dung mới" (FR-015 tách rõ hai chuyện). Chúng được gom thành một helper dùng chung riêng, đặt cạnh guard, nhưng không trộn ngữ nghĩa. Trộn hai câu hỏi vào một cổng là đúng loại abstraction sai mà Nguyên tắc IV cảnh báo.

### 3. Giới hạn lịch sử — nâng sàn thời gian sẵn có

Các truy vấn lịch sử hiện đã có sẵn khuôn này ([MessageRepositoryImpl.java:168](../../chat-backend/src/main/java/com/example/chat/chat/message/MessageRepositoryImpl.java#L168)):

```sql
AND m.created_at > COALESCE(
    (SELECT cm.history_cleared_at FROM conversation_members cm ...),
    '1970-01-01'::timestamptz)
```

Mốc tham gia không thành điều kiện lọc thứ hai — nó **nâng chính cái sàn đó lên**. Tầng service tính một giá trị duy nhất rồi truyền xuống như tham số:

```
visibleFrom = max(historyClearedAt, cờ bật ? EPOCH : joinedAt)
```

Đổi lấy: truy vấn không phải join thêm bảng `room_settings`, kế hoạch thực thi giữ nguyên hình dạng, và cùng một giá trị `visibleFrom` dùng lại được cho cả bảy lối đọc thay vì mỗi nơi tự viết một luật.

Bảy lối phải bịt, mỗi lối cần một test riêng:

| Lối | Nơi sửa |
|---|---|
| Danh sách tin nhắn | `MessageRepositoryImpl` (3 truy vấn) |
| Nhảy tới tin (bookmark/tìm kiếm) | `MessageHistoryWindow.jumpTo` |
| Tìm kiếm tin nhắn | `chat/conversation/search/` |
| Bản xem trước ở danh sách hội thoại | `ConversationSummaryRepository` (4 chỗ) |
| Nội dung đã ghim | `PinService` (danh sách ghim) |
| Trích dẫn trả lời | `MessageService.buildPayload` (phần parent) |
| Ghi chú / bình chọn / nhắc hẹn | `NoteService`, `PollService`, `AppointmentService` (đường liệt kê) |

Lối cuối là phần **mở rộng phạm vi từ stage clarify** — không có trong mô tả ban đầu.

### 4. Nhãn vai trò — dữ liệu từ server, quyết định hiển thị ở client

`MessagePayload` thêm `senderRole` cho tin nhóm. Cờ "Đánh dấu tin nhắn từ trưởng/phó nhóm" **không** lọc ở server: server luôn trả vai trò, client hiển thị nhãn hay không tuỳ cờ.

Lý do đi ngược FR-021 ở riêng chỗ này: vai trò thành viên vốn đã công khai qua `GET /api/rooms/{id}/members`, nên giấu nó trong payload tin nhắn không bảo vệ được gì. Đổi lại, lọc ở server nghĩa là mỗi lần bật/tắt cờ phải đẩy lại toàn bộ lịch sử đang mở trên client. FR-021 nói về **quyền**, không về hiển thị — phân biệt này ghi lại trong research.md để lần sau không ai "sửa nhầm".

Vai trò là vai trò **hiện tại** của người gửi (theo Assumptions của spec), nên không cần lưu lịch sử vai trò.

### 5. Đồng bộ realtime và tin hệ thống

Sửa cấu hình → một sự kiện `room.settings.updated` qua `OutboxService` lên kênh `chat:room:{id}` sẵn có, mang theo **toàn bộ** bộ cấu hình mới (không phải delta — client thay nguyên khối, tránh trạng thái lệch khi lỡ mất một sự kiện).

Hai cờ ở FR-024a còn sinh thêm một tin hệ thống thật trong hàng tin, dùng đúng đường persist mà tin "Nhóm đã được tạo" đang dùng.

### 6. Frontend

`roomSettingsProvider(roomId)` là nguồn sự thật duy nhất cho cả màn Quản lý nhóm lẫn các điểm ẩn/hiện nút. Nó nạp lần đầu qua repository và nghe sự kiện realtime để tự cập nhật.

Màn Quản lý nhóm chuyển từ `StatefulWidget` với `bool` cục bộ sang đọc provider; mỗi lần gạt gọi repository và cập nhật lạc quan, thất bại thì trả về giá trị cũ kèm thông báo.

Ô soạn tin: khi cờ gửi tin tắt và người dùng không phải admin thì vô hiệu kèm lý do tại chỗ. Chỉ vô hiệu đúng ô soạn chứ không khoá cả màn chat — FR-013a giữ thả cảm xúc và bỏ phiếu hoạt động. Nội dung đang gõ dở giữ nguyên, không xoá (US2 kịch bản 3).

## Complexity Tracking

Không có vi phạm Constitution Check cần miễn trừ. Hai điểm dưới đây không phải vi phạm nhưng cần ghi lại vì dễ bị "dọn nhầm" về sau:

| Điểm | Vì sao giữ như vậy | Phương án đơn giản hơn bị loại vì |
|---|---|---|
| `verifyPermission` (tạo nội dung) và helper `verifyCreatorOrAdmin` (sửa nội dung đã có) là hai đường riêng | FR-015 tách rõ hai câu hỏi: được tạo mới, và được sửa thứ mình đã tạo | Gộp thành một cổng khiến tắt quyền tạo cũng tước luôn khả năng người tạo sửa nội dung cũ của họ — sai hành vi |
| Cờ nhãn vai trò lọc ở client, không ở server | Vai trò đã công khai qua API thành viên; lọc ở server buộc phải đẩy lại lịch sử mỗi lần gạt cờ | Lọc ở server "cho nhất quán với FR-021" — nhưng FR-021 nói về quyền, không về hiển thị |
