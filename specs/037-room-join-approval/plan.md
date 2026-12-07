# Implementation Plan: Chế độ phê duyệt thành viên mới

**Branch**: `037-room-join-approval` | **Date**: 2026-09-25 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/037-room-join-approval/spec.md`

## Summary

Mở quyền "Thêm thành viên" cho mọi thành viên nhóm, và biến mục "Chế độ phê duyệt thành viên mới" thành cờ thứ 8 của cấu hình nhóm (029), mặc định **bật** cho mọi nhóm. Thành viên thường thêm người khi cờ bật thì mỗi người thành một yêu cầu trong bảng mới `room_join_requests`. Trưởng/phó nhóm duyệt hoặc từ chối. Duyệt đi qua đúng đường "đưa người vào nhóm" mà thêm thẳng đang dùng: đoạn đó được trích ra thành `RoomMemberAdmission`, nên hai đường không lệch nhau. Hai quản trị viên xử lý trùng được chặn bằng DELETE có đếm hàng. Bản app cũ giữ được: endpoint thêm cũ giữ nguyên hình dạng response, và ghi cấu hình thiếu cờ mới thì giữ nguyên giá trị.

## Technical Context

**Language/Version**: Java 17 (backend), Dart 3.x / Flutter 3.11+ (frontend)

**Primary Dependencies**: Spring Boot 3.3.5 (web, validation, data-jpa), Flyway, PostgreSQL. Frontend dùng Riverpod, go_router, `package:http`, `centrifuge`.

**Storage**: PostgreSQL. Migration `V69__room_join_approval.sql`: thêm cột vào `room_settings`, thêm bảng `room_join_requests`.

**Testing**: JUnit 5 + MockMvc + AssertJ + Testcontainers Postgres (`*IT`). Frontend dùng `flutter test` + `mocktail`.

**Target Platform**: Server Linux; client Web, Windows, macOS, Android, iOS.

**Project Type**: web-service + ứng dụng đa nền tảng.

**Performance Goals**: Yêu cầu mới hiện ở máy quản trị viên ≤3s (SC-002), người được duyệt thấy nhóm ≤3s (SC-003). Cả hai dựa vào outbox + Centrifugo sẵn có.

**Constraints**:
- Tương thích ngược với bản app cũ ở hai chỗ: ghi cấu hình 7 cờ (FR-005) và response `POST /members` (research QĐ-4).
- Không rò nhóm cho người đang chờ (FR-011). Người chờ không phải thành viên nên mọi cổng membership sẵn có tự chặn họ.
- Backend chạy một tiến trình, không cần khoá phân tán.

**Scale/Scope**: Nhóm tối đa 100 thành viên (`APP_ROOM_MAX_MEMBERS`), một lần thêm tối đa 99 người.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Nguyên tắc | Trạng thái | Ghi chú |
|---|---|---|
| **I. Dễ đọc** | PASS | `addMembers` hiện ~90 dòng. Tách thành: chọn đường (thẳng/chờ), `RoomMemberAdmission.admit`, `RoomJoinRequestService.submit`. Mỗi hàm một việc. Mã lỗi và outcome là hằng có tên. |
| **II. Module theo nghiệp vụ** | PASS | Sub-package `chat/room/joinrequest/` tự chứa controller/service/repository/entity/dto, cùng kiểu `chat/room/settings/`. Controller không gọi repository. Entity không lộ ra controller. |
| **III. Dễ mở rộng** | PASS | Link tham gia nhóm về sau chỉ cần gọi `RoomJoinRequestService.submit` với nguồn khác. Cờ thứ 8 đúng đường 029 đã dự liệu. Sĩ số tối đa đọc từ `AppProperties` sẵn có. |
| **IV. Không over-engineer** | PASS | `RoomMemberAdmission` có hai nơi gọi thật (thêm thẳng + duyệt). Không có "duyệt tất cả", không hạn dùng yêu cầu, không bảng lịch sử. |
| **V. Bảo mật** | PASS | Kiểm quyền tại lúc gọi (FR-022). Thành viên thường không dò được danh sách chặn (QĐ-5). Người chờ không nhận sự kiện nào. Không log PII mới. |
| **VI. Test ở biên** | PASS | Mỗi endpoint mới có IT happy + error. IT cũ khẳng định "thành viên thường thêm → 403" phải đổi theo hành vi mới đã được người dùng chốt. |
| **VII. Vietnamese-first** | PASS | Spec, `@DisplayName`, thông điệp lỗi, toast đều tiếng Việt. |

**Thay đổi hành vi của feature khác (đã được người dùng chốt 2026-09-25)**: Feature 014 "chỉ quản trị viên thêm thành viên" được nới thành "mọi thành viên thêm, có phê duyệt mặc định bật". Không nhóm nào bị nới quyền âm thầm, vì cờ mặc định bật với cả nhóm cũ.

**Re-check sau Phase 1**: PASS. Thiết kế không thêm lớp trừu tượng nào ngoài `RoomMemberAdmission` đã biện minh ở trên.

## Project Structure

### Documentation (this feature)

```text
specs/037-room-join-approval/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── room-join-requests-api.yaml
│   └── realtime-events.md
├── checklists/requirements.md
└── tasks.md             # /speckit-tasks
```

### Source Code

```text
chat-backend/src/main/
├── resources/db/migration/V69__room_join_approval.sql            [MỚI]
└── java/com/example/chat/
    ├── chat/room/
    │   ├── RoomMemberAdmission.java                              [MỚI] đường duy nhất đưa người vào nhóm
    │   ├── RoomAutoNameService.java                              [SỬA] refreshAfterMembershipChange — gom bước ghép tên + room.updated dùng chung
    │   ├── RoomMembershipService.java                            [SỬA] addMembers chọn đường; blockMember huỷ yêu cầu
    │   ├── RoomController.java                                   [SỬA] thêm POST /member-additions
    │   ├── RoomDtos.java                                         [SỬA] AddMembersResultDto
    │   ├── RoomDissolveCleanup.java                              [SỬA] xoá yêu cầu chờ
    │   ├── settings/RoomSettingsEntity.java                      [SỬA] cờ requireMemberApproval
    │   ├── settings/RoomSettingsDtos.java                        [SỬA] trường nullable (QĐ-3)
    │   ├── settings/RoomSettingsService.java                     [SỬA] applyTo giữ nguyên khi null; asMap thêm khoá
    │   └── joinrequest/                                          [MỚI]
    │       ├── RoomJoinRequestEntity.java
    │       ├── RoomJoinRequestRepository.java
    │       ├── RoomJoinRequestService.java                       submit / list / approve / reject / cancelFor
    │       ├── RoomJoinRequestController.java
    │       ├── RoomJoinRequestDtos.java
    │       └── JoinRequestOutcome.java                           approved | rejected | cancelled
    └── common/realtime/RealtimeEvents.java                       [SỬA] joinRequestCreated / joinRequestResolved

chat-backend/src/test/java/com/example/chat/chat/room/
├── joinrequest/RoomJoinRequestIT.java                            [MỚI] đề xuất, duyệt, từ chối, trùng, đầy, chặn, giải tán
├── RoomMemberManagementIT.java                                   [SỬA] thành viên thường thêm khi cờ tắt/bật
└── settings/RoomSettingsControllerIT.java                        [SỬA] cờ thứ 8 + bản cũ gửi thiếu cờ

chat_frontend/lib/
├── data/models/room_settings.dart                                [SỬA] requireMemberApproval
├── data/models/room_join_request.dart                            [MỚI]
├── data/models/add_members_result.dart                           [MỚI]
├── data/room_repository.dart                                     [SỬA] addRoomMembers → member-additions; list/approve/reject
├── services/centrifugo_service.dart                              [SỬA] parse 2 type mới vào RoomManagementEvent
├── features/chat/global_chat_listener.dart                       [SỬA] nhánh isJoinRequestChange
├── features/chat/chat_screen.dart                                [SỬA] dải báo + bỏ qua event + reset subview
├── features/chat/room/room_state.dart                            [SỬA] roomJoinRequestsProvider, roomJoinRequestsOpenProvider
├── features/chat/room/add_members_feedback.dart                  [MỚI] hàm thuần dựng câu toast từ kết quả
├── features/chat/room/room_add_members_screen.dart               [SỬA] đánh dấu "Đang chờ duyệt", toast theo kết quả
├── features/chat/room/room_members_screen.dart                   [SỬA] nút thêm cho mọi thành viên
├── features/chat/room/widgets/room_quick_actions.dart            [SỬA] nút thêm cho mọi thành viên
├── features/chat/room/widgets/room_members_list_view.dart        [SỬA] nút thêm cho mọi thành viên
├── features/chat/room/widgets/room_manage_view.dart              [SỬA] công tắc thật + mục "Duyệt thành viên (N)"
├── features/chat/room/widgets/room_join_requests_view.dart       [MỚI] subview danh sách duyệt
├── features/chat/room/widgets/room_join_request_banner.dart      [MỚI] dải báo trong khung chat
├── features/chat/widgets/invite_group_modal.dart                 [SỬA] mời vào nhóm cũng báo đúng khi phải chờ duyệt
├── features/chat/info/conversation_info_panel.dart               [SỬA] render subview mới
├── features/chat/info/conversation_info_screen.dart              [SỬA] inSubview gồm subview mới
└── features/chat/widgets/chat_header.dart                        [SỬA] reset cờ subview mới

chat_frontend/test/
├── data/models/room_settings_test.dart                           [MỚI/SỬA] cờ thứ 8, mặc định true, JSON thiếu khoá
├── features/chat/room/add_members_feedback_test.dart             [MỚI]
└── features/chat/room/room_join_requests_view_test.dart          [MỚI] duyệt/từ chối, 409

docs-app-chat/api.md                                              [SỬA] endpoint mới, deprecated POST /members
```

**Structure Decision**: Backend thêm sub-package `chat/room/joinrequest/`, giống `chat/room/settings/`. Phụ thuộc hai chiều giữa `room` và sub-package (`RoomMembershipService` → `RoomJoinRequestService` → `RoomAccessGuard`/`RoomMemberAdmission`) theo đúng tiền lệ của `settings`. Không có vòng phụ thuộc constructor: `RoomJoinRequestService` không phụ thuộc `RoomMembershipService`. Frontend nằm gọn trong `features/chat/room/`, cùng tầng `data/` và `services/` sẵn có.

## Luồng chính

### Thêm người (`RoomMembershipService.addMembers`)

```
loadActiveRoom → verifyMembership
newIds = requested − existing members        (rỗng → 400 MEMBER_ALREADY_EXISTS)
users  = findAllById(newIds)                 (thiếu → 400 INVALID_MEMBER)
isAdmin = caller.isAdmin()
if !isAdmin: tách blocked/locked → skipped
if isAdmin || !settings.requireMemberApproval:
     kiểm sĩ số → RoomMemberAdmission.admit(room, caller, users, "<@caller> đã thêm …")
else:
     room đầy → 400 MEMBER_LIMIT_EXCEEDED
     pending = RoomJoinRequestService.submit(room, caller, users)
added ∪ pending rỗng → 400 MEMBER_NOT_ADDABLE
return AddMembersResultDto(added, pending, skipped)
```

### `RoomMemberAdmission.admit(roomId, actorId, users, systemText)`

Tách nguyên văn từ `addMembers` hiện tại: bỏ chặn, lưu thành viên (joined_at = now), tin hệ thống, `room.member_added`, `room.joined`, ghép tên nhóm tự động. Thêm một bước: xoá yêu cầu chờ của những người vừa vào nhóm và phát `resolved(approved)` cho từng người có yêu cầu.

### Duyệt (`RoomJoinRequestService.approve`)

```
loadActiveRoom → verifyAdmin
request = findById (không có → 409)
user    = findById (không có / khoá → 400 ACCOUNT_INACTIVE)
sĩ số đủ → 400 MEMBER_LIMIT_EXCEEDED
deleteById đếm hàng = 0 → 409 JOIN_REQUEST_ALREADY_HANDLED
admit(roomId, approver, [user], "<@approver> đã duyệt <@user> vào nhóm theo đề xuất của <@proposer>")
```

`admit` xoá lại yêu cầu (lúc này 0 hàng, vô hại) và phát `resolved(approved)`. Để không phát đôi, `approve` xoá yêu cầu trước và `admit` chỉ phát `resolved` cho những hàng **nó** xoá được.

## Bẫy đã biết, áp dụng từ các feature trước

- Endpoint room trả `Mono`? `RoomController` hiện trả kiểu đồng bộ, không cần `asyncDispatch`. Kiểm lại lúc viết IT.
- MockMvc trả ISO-8859-1: so chuỗi tiếng Việt phải đọc `getContentAsString(StandardCharsets.UTF_8)`.
- DB test dùng chung, sống qua các lần chạy: IT tạo user/nhóm với id riêng mỗi lần chạy và dọn trong `@AfterEach`. `room_join_requests` cascade theo `conversations` và `users`, `requested_by` là SET NULL, nên không chặn việc dọn.
- `@Transactional` trên method của chính lớp test không có tác dụng (self-invocation).
- Baseline frontend có ~77 test đỏ sẵn. So với baseline, không so với 0.

## Complexity Tracking

Không có vi phạm constitution cần biện minh.
