---
description: "Task list — 037 Chế độ phê duyệt thành viên mới"
---

# Tasks: Chế độ phê duyệt thành viên mới

**Input**: Design documents from `specs/037-room-join-approval/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: Theo Constitution (Nguyên tắc VI), mọi endpoint công khai có IT happy path + error path. Test FE cho model, hàm dựng thông điệp và subview duyệt.

**Organization**: Theo user story của spec.md. Đường dẫn backend tương đối với `chat-backend/src/main/java/com/example/chat/`, test backend với `chat-backend/src/test/java/com/example/chat/`, frontend với `chat_frontend/`.

## Format: `[ID] [P?] [Story] Description`

---

## Phase 1: Setup

- [X] T001 Kiểm số migration kế tiếp (`ls chat-backend/src/main/resources/db/migration | sort -V | tail`), rồi tạo `chat-backend/src/main/resources/db/migration/V69__room_join_approval.sql` đúng như data-model.md: cột `room_settings.require_member_approval boolean NOT NULL DEFAULT true`, bảng `room_join_requests` (PK `(conversation_id,user_id)`, FK cascade, `requested_by` SET NULL), index `(conversation_id, requested_at)`, COMMENT giải thích vì sao DEFAULT true.

---

## Phase 2: Foundational (chặn mọi user story)

- [X] T002 [P] Thêm trường `requireMemberApproval` (mặc định `true`, getter/setter) vào `chat/room/settings/RoomSettingsEntity.java`. Cập nhật javadoc "7 cờ" → "8 cờ".
- [X] T003 [P] Thêm `Boolean requireMemberApproval` (KHÔNG `@NotNull`) làm trường cuối của `RoomSettingsDto` trong `chat/room/settings/RoomSettingsDtos.java`. `from(entity)` luôn điền. Javadoc nêu QĐ-3: null = giữ nguyên, để bản app cũ không tắt nhầm.
- [X] T004 Trong `chat/room/settings/RoomSettingsService.java`: `applyTo` chỉ ghi cờ khi `req.requireMemberApproval() != null`; `asMap` thêm khoá `requireMemberApproval`. Không thêm tin hệ thống cho cờ này (FR-006).
- [X] T005 [P] Thêm `joinRequestCreated(roomId, userId, requestedBy)` và `joinRequestResolved(roomId, userId, outcome)` cùng hằng type vào `common/realtime/RealtimeEvents.java` theo contracts/realtime-events.md.
- [X] T006 [P] Tạo `chat/room/joinrequest/JoinRequestOutcome.java` (enum APPROVED/REJECTED/CANCELLED, có `wireValue()` chữ thường), `RoomJoinRequestEntity.java` (`@EmbeddedId` như `RoomBlockedUserEntity`), `RoomJoinRequestRepository.java`: `findByIdConversationIdOrderByRequestedAtAsc`, `@Modifying` `deleteOne(roomId,userId)` trả `int`, `deleteAllInConversation(roomId)` trả `int`, `insertIfAbsent` native `ON CONFLICT DO NOTHING` trả `int`, `findPendingUserIds(roomId, userIds)`.
- [X] T007 Tạo `chat/room/RoomMemberAdmission.java`: trích NGUYÊN VĂN khối "bỏ chặn → lưu thành viên → tin hệ thống → room.member_added → room.joined → refreshAutoName" từ `RoomMembershipService.addMembers`. Chữ ký `List<RoomMemberDto> admit(String roomId, String actorId, List<User> users, String systemText)`. Thêm bước xoá yêu cầu chờ của từng người vừa vào nhóm, và phát `joinRequestResolved(APPROVED)` chỉ cho những hàng xoá được (QĐ-6). `refreshAutoName` chuyển theo.
- [X] T008 Sửa `RoomMembershipService.addMembers` gọi `RoomMemberAdmission.admit`, chưa đổi quyền (vẫn `verifyAdmin`). Chạy `RoomMemberManagementIT`, `RoomControllerIT`, `RoomBlockIT` phải xanh nguyên trạng. Đây là refactor không đổi hành vi.
- [X] T009 [P] Thêm `requireMemberApproval` (mặc định `true`) vào `chat_frontend/lib/data/models/room_settings.dart`: `defaults`, `fromJson` (thiếu khoá → true), `toJson`, `copyWith`, `==`, `hashCode`. Sửa doc "Bảy cờ".

**Checkpoint**: Migration chạy được, cấu hình có cờ thứ 8, hành vi thêm thành viên chưa đổi.

---

## Phase 3: User Story 1 — Đề xuất và duyệt (P1) 🎯 MVP

**Goal**: Thành viên thường thêm người khi cờ bật thì tạo yêu cầu chờ. Trưởng/phó nhóm thấy, duyệt, từ chối.

**Independent Test**: quickstart.md kịch bản 1, 2, 4.

### Backend

- [X] T010 [P] [US1] Tạo `chat/room/joinrequest/RoomJoinRequestDtos.java` với record `JoinRequestDto` theo data-model.md.
- [X] T011 [P] [US1] Thêm record `AddMembersResultDto(added, pendingUserIds, skippedUserIds)` vào `chat/room/RoomDtos.java`.
- [X] T012 [US1] Tạo `chat/room/joinrequest/RoomJoinRequestService.java`:
  - `submit(roomId, proposerId, List<User>)` → `insertIfAbsent` từng người, phát `joinRequestCreated` chỉ khi chèn mới, trả danh sách userId đang chờ (gồm cả người đã chờ trước);
  - `list(callerId, roomId)` → `verifyMembership`, nạp user theo lô (tránh N+1), dựng `JoinRequestDto` cũ nhất trước;
  - `approve(callerId, roomId, userId)` → `verifyAdmin`, tra yêu cầu (không có → 409 `JOIN_REQUEST_ALREADY_HANDLED`), tài khoản khoá/không tồn tại → 400 `ACCOUNT_INACTIVE`, sĩ số đủ → 400 `MEMBER_LIMIT_EXCEEDED`, `deleteOne` = 0 → 409, rồi `RoomMemberAdmission.admit` với tin `<@approver> đã duyệt <@user> vào nhóm theo đề xuất của <@proposer>` (bỏ vế sau khi proposer null), phát `resolved(APPROVED)`;
  - `reject(callerId, roomId, userId)` → `verifyAdmin`, `deleteOne` = 0 → 409, phát `resolved(REJECTED)`, không tin hệ thống.

  Mã lỗi là hằng có tên. Sĩ số đọc từ `AppProperties.room().maxMembers()`.
- [X] T013 [US1] Sửa `RoomMembershipService.addMembers` theo luồng ở plan.md: `verifyMembership` thay `verifyAdmin`, thành viên thường bỏ qua người bị chặn + tài khoản khoá (→ skipped), chọn đường thẳng/chờ theo vai trò + `RoomSettingsReader`. Đường chờ trả 400 `MEMBER_LIMIT_EXCEEDED` khi nhóm đã đầy. Không còn ai → 400 `MEMBER_NOT_ADDABLE`. Đổi kiểu trả về thành `AddMembersResultDto`. Tách hàm con để mỗi hàm ≤ ~30 dòng.
- [X] T014 [US1] Trong `chat/room/RoomController.java`: thêm `POST /{id}/member-additions` trả `AddMembersResultDto`. `POST /{id}/members` giữ response `List<RoomMemberDto>` = `result.added()`, javadoc ghi deprecated (QĐ-4).
- [X] T015 [US1] Tạo `chat/room/joinrequest/RoomJoinRequestController.java`: `GET /api/rooms/{id}/join-requests`, `POST /api/rooms/{id}/join-requests/{userId}/approve` (trả `RoomMemberDto`), `DELETE /api/rooms/{id}/join-requests/{userId}` (204). Chỉ gọi service.

### Backend tests

- [X] T016 [US1] Tạo `chat/room/joinrequest/RoomJoinRequestIT.java` (`@Nested` + `@DisplayName` tiếng Việt, comment FR). Các nhóm:
  - **Đề xuất**: thành viên thường thêm khi cờ bật → `pendingUserIds` chứa X, X không phải thành viên, `GET /api/rooms/{id}` bằng X → 403 (FR-011); đề xuất trùng → vẫn một hàng, người đề xuất gốc giữ nguyên (FR-016); người bị chặn → `skippedUserIds`, response không nêu lý do (FR-017); tài khoản khoá → skipped (FR-020); nhóm đầy → 400.
  - **Quản trị viên thêm**: vào thẳng dù cờ bật (FR-008a); thêm thẳng người đang chờ → hàng chờ sạch.
  - **Duyệt**: → X thành thành viên, joined_at ≈ lúc duyệt (FR-021), tin hệ thống chứa tham chiếu cả ba người (FR-012); thành viên thường duyệt → 403 (FR-022); nhóm đầy → 400, yêu cầu còn (FR-019); tài khoản khoá → 400 `ACCOUNT_INACTIVE`.
  - **Từ chối**: → hàng biến mất, X không là thành viên, không có tin hệ thống mới (FR-013); thành viên thường từ chối → 403.
  - **Danh sách**: thành viên thường đọc được, người ngoài → 403, thứ tự cũ nhất trước (FR-010).

  Đọc body bằng UTF-8. Dọn dữ liệu trong `@AfterEach`.
- [X] T017 [US1] Sửa `chat/room/RoomMemberManagementIT.java`: test cũ khẳng định "thành viên thường thêm → 403" đổi thành "thành viên thường thêm khi cờ bật → vào hàng chờ". Thêm test `POST /members` (cũ) vẫn trả mảng.

### Frontend

- [X] T018 [P] [US1] Tạo `lib/data/models/room_join_request.dart` và `lib/data/models/add_members_result.dart` (fromJson khoan dung).
- [X] T019 [US1] Trong `lib/data/room_repository.dart`: `addRoomMembers` gọi `member-additions`, trả `AddMembersResult`; thêm `listJoinRequests`, `approveJoinRequest`, `rejectJoinRequest`.
- [X] T020 [US1] Trong `lib/services/centrifugo_service.dart`: thêm `room.join_request.created` / `room.join_request.resolved` vào nhánh parse `RoomManagementEvent`, getter `isJoinRequestChange`, cập nhật doc liệt kê type.
- [X] T021 [US1] Trong `lib/features/chat/room/room_state.dart`: thêm `roomJoinRequestsOpenProvider` (StateProvider<bool>) và `roomJoinRequestsProvider` (FutureProvider.autoDispose.family, cùng mẫu `roomBlockedMembersProvider`).
- [X] T022 [US1] Trong `lib/features/chat/global_chat_listener.dart`: `RoomManagementEvent` có `isJoinRequestChange` → chỉ invalidate `roomJoinRequestsProvider(roomId)` rồi dừng. Trong `lib/features/chat/chat_screen.dart` `_handleRoomManagementEvent`: return sớm với loại này.
- [X] T023 [P] [US1] Tạo `lib/features/chat/room/add_members_feedback.dart`: hàm thuần `String describeAddMembersResult(AddMembersResult)` cho các tổ hợp: chỉ vào thẳng / chỉ chờ / trộn / có bỏ qua. Test ở `test/features/chat/room/add_members_feedback_test.dart`.
- [X] T024 [US1] Sửa `lib/features/chat/room/room_add_members_screen.dart`: nạp thêm danh sách chờ song song với thành viên, người đang chờ hiện "Đang chờ duyệt" và không chọn được (FR-008c). Sau khi gửi thì toast bằng `describeAddMembersResult`.
- [X] T025 [P] [US1] Mở nút "Thêm thành viên" cho mọi thành viên (FR-024): `lib/features/chat/room/widgets/room_quick_actions.dart` (bỏ `dimmed` + toast admin-only), `lib/features/chat/room/widgets/room_members_list_view.dart` (bỏ điều kiện `amIAdmin` quanh `_AddMemberButton`), `lib/features/chat/room/room_members_screen.dart` (bỏ `if (amIAdmin)` ở action).
- [X] T026 [US1] Tạo `lib/features/chat/room/widgets/room_join_requests_view.dart`: subview header back + tiêu đề "Duyệt thành viên", danh sách (avatar, tên, "Do {người đề xuất} thêm · {thời điểm}"), nút Duyệt / Từ chối. Tài khoản khoá: ẩn Duyệt, giữ Từ chối. Trạng thái rỗng, lỗi nạp. Lỗi → `showErrorToast`. Chỉ quản trị viên thấy nút.
- [X] T027 [US1] Nối subview: `lib/features/chat/info/conversation_info_panel.dart` (ưu tiên đặt trước `manageOpen` như `leadersOpen`, thêm vào `inSubview`), `lib/features/chat/info/conversation_info_screen.dart` (`inSubview`), reset cờ trong `chat_screen.dart` `_closeInfoPanelSubviews` và 2 chỗ reset trong `lib/features/chat/widgets/chat_header.dart`.
- [X] T028 [US1] Trong `lib/features/chat/room/widgets/room_manage_view.dart`: thêm mục "Duyệt thành viên" kèm số đếm ngay dưới công tắc phê duyệt, mở `roomJoinRequestsOpenProvider`. Hiện khi cờ bật HOẶC còn yêu cầu (FR-014). Sửa doc đầu file: bỏ "Chặn khỏi nhóm" và "phê duyệt" khỏi danh sách "Sắp có".
- [X] T029 [US1] Tạo `lib/features/chat/room/widgets/room_join_request_banner.dart`: chỉ quản trị viên (đọc `conversationInfoProvider`/`amIAdmin`), chỉ khi N>0: "N yêu cầu tham gia đang chờ duyệt". Chạm: wide → bật `infoPanelOpenProvider` + `roomManageOpenProvider` + `roomJoinRequestsOpenProvider`; mobile → đặt hai cờ subview rồi `context.push('/chat/$roomId/info')`. Gắn vào `chat_screen.dart` ngay dưới `AppointmentAlertBanner`, chỉ khi `_isRoom`.
- [X] T030 [US1] Widget test `test/features/chat/room/room_join_requests_view_test.dart`: hiển thị danh sách, bấm Duyệt gọi repository với đúng userId, lỗi 409 hiện toast (mock repository bằng mocktail).

**Checkpoint**: US1 chạy trọn: đề xuất → dải báo → duyệt/từ chối.

---

## Phase 4: User Story 2 — Bật/tắt chế độ phê duyệt (P1)

**Goal**: Công tắc thật, lưu bền, đồng bộ. Tắt thì thành viên thêm thẳng.

**Independent Test**: quickstart.md kịch bản 3, 7.

- [X] T031 [US2] Trong `lib/features/chat/room/widgets/room_manage_view.dart`: thay `_UnavailableRow('Chế độ phê duyệt thành viên mới')` bằng `_SwitchRow` ghi `requireMemberApproval` (FR-023). Giữ `_UnavailableRow` cho "link tham gia nhóm".
- [X] T032 [P] [US2] Sửa `chat/room/settings/RoomSettingsControllerIT.java`: GET nhóm mới → `requireMemberApproval=true`; PUT đổi được và sự kiện realtime có khoá mới; PUT 7 cờ (thiếu khoá) → cờ giữ nguyên (FR-005); đổi cờ phê duyệt không sinh tin hệ thống (FR-006); thành viên thường PUT → 403.
- [X] T033 [P] [US2] Thêm vào `RoomJoinRequestIT.java` nhóm "Cờ phê duyệt tắt": thành viên thường thêm → vào thẳng, tin hệ thống ghi thành viên đó là người thêm (FR-008); tắt cờ khi còn yêu cầu → yêu cầu còn, vẫn duyệt được (FR-014).
- [X] T034 [P] [US2] Test `test/data/models/room_settings_test.dart`: mặc định `requireMemberApproval=true`, JSON thiếu khoá → true, `toJson` có khoá.

**Checkpoint**: US1 + US2 đủ lời hứa của màn hình.

---

## Phase 5: User Story 3 — Nhất quán giữa các quản trị viên (P2)

**Goal**: Mỗi yêu cầu chỉ một kết quả, danh sách tự cập nhật ở mọi máy.

**Independent Test**: quickstart.md kịch bản 5.

- [X] T035 [US3] Thêm vào `RoomJoinRequestIT.java` nhóm "Xử lý trùng": duyệt hai lần → lần hai 409; duyệt rồi từ chối → 409 và người đó vẫn là thành viên; phó nhóm bị hạ rồi duyệt → 403 (FR-015, FR-022, SC-005).
- [X] T036 [US3] Trong `room_join_requests_view.dart`: gặp 409 thì toast "Yêu cầu đã được xử lý" và invalidate `roomJoinRequestsProvider` để danh sách khớp server. Đảm bảo T030 phủ nhánh này.

---

## Phase 6: Ràng buộc chéo & hoàn thiện

- [X] T037 Thêm `RoomJoinRequestService.cancelFor(roomId, userId)` (xoá yêu cầu, phát `resolved(CANCELLED)` khi xoá được), gọi từ `RoomMembershipService.blockMember` (FR-018).
- [X] T038 Trong `chat/room/RoomDissolveCleanup.java`: `purge` xoá mọi yêu cầu chờ của nhóm, cập nhật log và javadoc.
- [X] T039 Thêm vào `RoomJoinRequestIT.java` nhóm "Chặn & giải tán": chặn người đang chờ → hàng biến mất; giải tán nhóm → không còn hàng nào của nhóm.
- [X] T040 [P] Cập nhật `docs-app-chat/api.md`: `member-additions`, 3 endpoint join-requests, cờ `requireMemberApproval`, `POST /members` deprecated, 2 sự kiện realtime.
- [X] T041 Chạy `cd chat-backend && ./mvnw test`, đọc surefire (không chỉ dump) để khẳng định xanh.
- [X] T042 Chạy `cd chat_frontend && dart format lib test && flutter analyze && flutter test`, so số test đỏ với baseline ~77 và xác nhận test mới xanh.
- [ ] T044 Kiểm tay theo `specs/037-room-join-approval/quickstart.md` (8 kịch bản, cần 3 tài khoản + 2 thiết bị). Đo SC-002/SC-003 ở kịch bản 1. Việc này để người dùng làm, ghi lại kết quả.
- [X] T043 Rà lại: không còn tham chiếu `adminOnlyAddMember` trong code (giữ khoá l10n nếu gỡ sinh diff lớn), không còn chuỗi "Sắp có" cho mục phê duyệt.

---

## Dependencies & Execution Order

- **Phase 1 → Phase 2 → (US1, US2, US3) → Phase 6.**
- T007 → T008 → T013 (refactor trước, đổi hành vi sau).
- T012 cần T006, T007, T010. T013 cần T011, T012. T014/T015 cần T012/T013.
- FE: T018 → T019 → T024/T026. T020 → T022. T021 → T026/T028/T029. T027 cần T026.
- US2: T031 cần T009. T032/T033 cần T004, T013.
- US3 cần US1 (T012, T026).
- T037–T039 cần T012.

## Parallel Opportunities

- Phase 2: T002, T003, T005, T006, T009 song song.
- US1: T010, T011, T018, T023, T025 song song. Backend (T012–T017) và frontend (T018–T030) song song sau khi chốt contract.
- US2: T032, T033, T034 song song.

## Implementation Strategy

1. **MVP** = Phase 1–3 (US1): thành viên đề xuất, quản trị viên duyệt, cờ mặc định bật nên không cần công tắc vẫn đúng lời hứa an toàn.
2. Thêm US2 (công tắc): chỉ thêm UI + test, backend đã đọc cờ từ Phase 2.
3. US3 và Phase 6 hoàn thiện độ tin cậy và dọn dẹp.
