---

description: "Task list — Màn chi tiết bình chọn trong nhóm chat"
---

# Tasks: Màn chi tiết bình chọn trong nhóm chat

**Input**: Design documents từ `/specs/026-room-poll/`

**Prerequisites**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/)

**Tests**: Theo Constitution (Nguyên tắc VI). Thay đổi backend chạm hành vi quan sát được qua HTTP → bắt buộc integration test. Frontend: quy tắc dựng nhóm và hồi quy chạm-avatar là **bắt buộc** vì đó là hai chỗ rủi ro nhất của feature (research R6, R9).

**Organization**: Nhóm theo user story để triển khai và kiểm thử độc lập.

## Format: `[ID] [P?] [Story] Mô tả`

- **[P]**: chạy song song được (khác file, không phụ thuộc task chưa xong)
- **[Story]**: user story tương ứng (US1, US2, US3)

## Path Conventions

Web application — backend `chat-backend/src/`, frontend `chat_frontend/lib/`, test frontend `chat_frontend/test/`.

---

## Phase 1: Setup

**Purpose**: Không có phụ thuộc mới, không có migration — phase này chỉ xác nhận điểm xuất phát.

- [X] T001 Xác nhận đang ở branch `026-room-poll`, `make up` chạy được, `./mvnw test -Dtest=PollControllerIT` và `flutter test` xanh trước khi sửa gì (mốc so sánh hồi quy)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Thứ tự dữ liệu tất định từ server + quy tắc dựng nhóm đã được test. Mọi user story đều dựa lên hai thứ này.

**⚠️ CRITICAL**: Không bắt đầu user story nào trước khi phase này xong.

### Backend — đảm bảo thứ tự `voterIds`

- [X] T002 Thay `findByPollId` bằng `findByPollIdOrderByCreatedAtAscUserIdAsc` trong `chat-backend/src/main/java/com/example/chat/chat/poll/PollVoteRepository.java`, kèm comment "vì sao" nêu rõ thứ tự là hợp đồng client dựa vào (research R1)
- [X] T003 Cập nhật `PollQueryService.buildRef` gọi method mới trong `chat-backend/src/main/java/com/example/chat/chat/poll/PollQueryService.java` — chỉ đổi lời gọi, không đổi logic dựng `PollRef`
- [X] T004 Thêm `@Nested "Thứ tự người bỏ phiếu"` vào `chat-backend/src/test/java/com/example/chat/chat/poll/PollControllerIT.java`: (a) ba người bỏ phiếu A→B→C cho cùng phương án ⇒ `voterIds == [A,B,C]`; (b) sau khi người thứ tư bỏ phiếu ở phương án khác, thứ tự ba người trên không đổi. `@DisplayName` tiếng Việt, AAA, trace `// FR-007a`

### Frontend — view-model và quy tắc dựng nhóm

- [X] T005 Tạo `chat_frontend/lib/features/chat/widgets/poll_detail_sheet.dart` với view-model `PollVoter` (userId · displayName · avatar · isMe · hasLeft, getter `label`) và `PollDetailGroup` (optionId · title · voters) theo [data-model.md](data-model.md) mục 3
- [X] T006 Trong cùng file, viết hàm thuần `buildPollDetailGroups(...)` gom người bỏ phiếu theo từng phương án (FR-002) và cài đặt 5 quy tắc ở [data-model.md](data-model.md) mục 4: lọc phương án 0 phiếu, sắp nhóm theo `(-voteCount, chỉ số gốc)`, giữ thứ tự voter của server rồi đưa `isMe` lên đầu, nhóm "Chưa bình chọn" xếp cuối và ẩn khi rỗng
- [X] T007 Tạo `chat_frontend/test/features/chat/widgets/poll_detail_sheet_test.dart` test `buildPollDetailGroups` **không dựng widget**: sắp giảm dần (FR-003), bằng phiếu giữ thứ tự gốc qua nhiều lần gọi (FR-003, SC-005 — research R6), ẩn phương án 0 phiếu (FR-005), `isMe` đứng đầu (FR-007b), nhóm "Chưa bình chọn" ở cuối + ẩn khi rỗng (FR-017, FR-018), người đã rời nhóm hiện ở nhóm phương án nhưng không ở "Chưa bình chọn" (FR-015b), tổng người mỗi nhóm khớp `voteCount` (FR-015a)
- [X] T008 Thêm vào `chat_frontend/lib/features/chat/chat_screen.dart` hai hàm resolve theo hợp đồng [poll-detail-ui.md](contracts/poll-detail-ui.md): `_pollVotersOf(List<String> userIds)` giữ nguyên thứ tự đầu vào và đặt `hasLeft` khi không tra được người; `_pollNonVotersOf(Set<String> votedUserIds)` = `_roomMembers` trừ đi người đã bỏ phiếu. Dùng lại khuôn `_reactionUsersOf` cho nhánh DM (peer + `_peerAvatar`)

**Checkpoint**: `./mvnw test -Dtest=PollControllerIT` và `flutter test test/features/chat/widgets/poll_detail_sheet_test.dart` xanh. Quy tắc nghiệp vụ đã bị khoá bằng test trước khi vẽ giao diện.

---

## Phase 3: User Story 1 — Xem ai đã chọn phương án nào (P1) 🎯 MVP

**Goal**: Người dùng mở được màn chi tiết "Chi tiết bình chọn" và thấy ai chọn gì, cập nhật realtime.

**Independent Test**: Nhóm ≥4 thành viên, vài người bỏ phiếu khác phương án → mở màn chi tiết → đúng người vào đúng nhóm, thứ tự phiếu giảm dần, có nhóm "Chưa bình chọn" ở cuối; người khác bỏ phiếu thì màn chi tiết tự cập nhật.

### Màn chi tiết

- [X] T009 [US1] Dựng widget màn chi tiết trong `chat_frontend/lib/features/chat/widgets/poll_detail_sheet.dart`: thanh tiêu đề "Chi tiết bình chọn" với nút quay lại và nút đóng riêng biệt (FR-008), thân là `SingleChildScrollView` + `Column` các nhóm, mỗi nhóm có tiêu đề `<phương án> (N)` và lưới 2 cột người bỏ phiếu (FR-004, FR-006, research R8)
- [X] T010 [US1] Dựng ô người bỏ phiếu dùng `AvatarWithPresence` + tên; "Bạn" cho chính mình (FR-007), nhãn "Người dùng đã rời nhóm" + ảnh trung tính cho `hasLeft` (FR-015), cắt tên dài bằng ellipsis một dòng
- [X] T011 [US1] Phân biệt thị giác nhóm "Chưa bình chọn" bằng hai dấu hiệu kiểm chứng được: ảnh đại diện `opacity 0.5` và tiêu đề dùng màu chữ phụ (`AppColors.textSecondary`) thay vì màu chữ chính (FR-019)
- [X] T012 [US1] Thêm trạng thái rỗng **"Chưa có ai bình chọn"** bên trong màn chi tiết khi không nhóm phương án nào có phiếu (FR-012) — lưu ý chuỗi này **khác** chuỗi trên bubble ở T016, hai thành phần không được dùng chung chữ
- [X] T013 [US1] Viết `showPollDetail(...)` theo chữ ký ở [poll-detail-ui.md](contracts/poll-detail-ui.md): `showModalBottomSheet` khi màn hẹp, `showDialog` khi `isWideLayout` (FR-020) — theo đúng nhánh của `showReactionUsers`. Lớp phủ **không** nhận callback bỏ phiếu nào (FR-021)
- [X] T014 [US1] Cuộn tới nhóm của phương án vừa chạm: gắn `GlobalKey` cho tiêu đề nhóm, gọi `Scrollable.ensureVisible` trong `addPostFrameCallback` khung hình đầu (FR-001a, research R7)

### Lối vào từ bubble

- [X] T015 [US1] Trong `chat_frontend/lib/features/chat/widgets/message_bubble_poll.dart`, tách hàng ảnh đại diện ra khỏi `InkWell` bỏ phiếu và bọc bằng `GestureDetector` riêng gọi `onShowDetail(optionId)` (FR-001, FR-001b, research R9 — **rủi ro cao nhất của feature**)
- [X] T016 [US1] Thêm dòng **"Xem ai đã bình chọn"** chạm được ở vị trí hàng ảnh đại diện khi phương án chưa có phiếu nào, để màn chi tiết vẫn mở được (FR-001c)
- [X] T017 [US1] Thêm props `onShowDetail` và `resolveVoters` vào `MessageBubblePoll` và truyền xuống từ `chat_frontend/lib/features/chat/widgets/message_bubble.dart`

### Realtime

- [X] T018 [US1] Thêm `ValueNotifier<Poll?> _openPollDetail` vào `chat_frontend/lib/features/chat/chat_screen.dart`; set khi mở màn chi tiết, gán `null` khi đóng (research R4)
- [X] T019 [US1] Mở rộng `_applyPollUpdate` cập nhật `_openPollDetail.value` khi `poll.id` trùng — giữ nguyên nhánh cập nhật `_messages` đang có (FR-009)
- [X] T020 [US1] Bọc thân màn chi tiết trong `ValueListenableBuilder`, dựng lại nhóm bằng đúng `buildPollDetailGroups` của lần mở đầu; tự đóng khi giá trị về `null`
- [X] T021 [US1] Nối `onShowDetail` của bubble tới `showPollDetail` trong `chat_screen.dart`, truyền `_pollVotersOf`, `_pollNonVotersOf` và `scrollToOptionId`

### Test

- [X] T022 [P] [US1] Tạo `chat_frontend/test/features/chat/widgets/message_bubble_poll_test.dart` với test hồi quy **quan trọng nhất**: chạm hàng ảnh đại diện gọi `onShowDetail` và **không** gọi `onVote` (FR-001b); chạm thân phương án vẫn gọi `onVote` như cũ
- [X] T023 [P] [US1] Bổ sung vào `poll_detail_sheet_test.dart` test dựng widget: lưới 2 cột (FR-006), nhãn "Bạn" và "Người dùng đã rời nhóm" (FR-007, FR-015), trạng thái rỗng (FR-012), không có phần tử nào bỏ phiếu được (FR-021), nhóm "Chưa bình chọn" có `opacity 0.5` + tiêu đề màu phụ (FR-019), và **dựng 200 người giả không lỗi tràn bố cục** (SC-006)

**Checkpoint**: US1 dùng được độc lập — chạy bước 1–10 của [quickstart.md](quickstart.md). Đây là MVP giao được.

---

## Phase 4: User Story 2 — Nhận ra người quen ngay trên bình chọn (P2)

**Goal**: Hàng ảnh đại diện trên bubble hiện ảnh thật thay vì hình người chung chung.

**Independent Test**: Vài thành viên có ảnh đại diện bỏ phiếu → xem bubble trong khung chat → thấy đúng ảnh của họ, không phải biểu tượng người xám.

- [X] T024 [US2] Thay `_MiniAvatar` (màu suy từ `userId` + `Icons.person`) bằng ảnh đại diện thật trong `chat_frontend/lib/features/chat/widgets/message_bubble_poll.dart`, dùng `resolveVoters` đã có từ T017 và `AvatarWithPresence` cỡ nhỏ (FR-013)
- [X] T025 [US2] Người chưa đặt ảnh dùng ảnh thay thế theo chữ cái đầu của tên (hành vi sẵn có của `AvatarWithPresence`), không rơi về biểu tượng người chung chung (FR-013)
- [X] T026 [US2] Giữ **nguyên trần 6 ảnh** như hiện tại, đưa lên hằng số có tên, và cho chỉ báo "+N" chạm được để mở màn chi tiết (FR-001) — cùng vùng chạm đã tách ở T015
- [X] T027 [P] [US2] Bổ sung `message_bubble_poll_test.dart`: hiển thị đúng số ảnh tối đa + "+N" khi vượt trần; người không tra được tên vẫn render không lỗi

**Checkpoint**: US1 + US2 cùng chạy — bước 1 và 2 của quickstart cho kết quả đúng.

---

## Phase 5: User Story 3 — Hiểu đúng con số khi được chọn nhiều phương án (P3)

**Goal**: Phân biệt rõ "số người tham gia" và "tổng số lượt chọn".

**Independent Test**: Bình chọn cho phép chọn nhiều, 3 người bỏ 7 lượt → màn chi tiết nêu rõ cả hai con số; một người xuất hiện ở nhiều nhóm.

- [X] T028 [US3] Thêm dòng tóm tắt đầu màn chi tiết trong `poll_detail_sheet.dart`: `totalVoters` người tham gia · tổng `voteCount` lượt chọn — **chỉ hiện khi `poll.allowMultiple`**, vì với chọn một hai số bằng nhau (FR-011, [data-model.md](data-model.md) mục 2)
- [X] T029 [P] [US3] Bổ sung `poll_detail_sheet_test.dart`: bình chọn chọn nhiều hiện đủ hai con số; bình chọn chọn một **không** hiện dòng này; một người có mặt ở nhiều nhóm

**Checkpoint**: Cả ba story xong — chạy trọn 15 bước quickstart.

---

## Phase 6: Polish & Cross-Cutting

**Ba yêu cầu cố ý không có task** — ghi lại để lần review sau không tưởng là bỏ sót:

| FR | Vì sao không có task |
|---|---|
| FR-002 (gom theo phương án) | Là chính nội dung của T006 — không tách task riêng cho một mệnh đề của cùng một hàm |
| FR-010 (mọi thành viên xem được) · FR-014 (không làm chậm) | Thoả bởi thiết kế: không có endpoint mới nên mô hình quyền không đổi; không gọi API khi mở nên không có độ trễ mạng (research R2, R3) |
| FR-016 (biểu tượng cảm xúc) | Giới hạn đã chốt — dùng nguyên cơ chế render chữ của ứng dụng, không xử lý riêng. Cờ vùng lãnh thổ hiển thị sai trên Windows là **giới hạn đã biết**, xem [research.md](research.md) R10 |


- [X] T030 [P] Cập nhật `docs-app-chat/api.md` phần bình chọn: ghi đảm bảo thứ tự `voterIds` theo [poll-voter-order.md](contracts/poll-voter-order.md) — nêu rõ đây là bất biến client dựa vào
- [X] T031 [P] Cập nhật `docs-app-chat/roadmap.md` đánh dấu feature 026
- [X] T032 Chạy `dart format .` trong `chat_frontend/`, `flutter test` toàn bộ và `cd chat-backend && ./mvnw verify` — cả hai phải xanh
- [ ] T033 Chạy trọn 15 bước smoke thủ công ở [quickstart.md](quickstart.md) trên ít nhất 2 thiết bị (một hẹp, một rộng), đặc biệt bước 5 (realtime khi màn chi tiết đang mở), bước 7 (thứ tự ổn định), bước 9 (người đã rời nhóm), bước 15 (tải 200 phiếu — SC-006)

> **Lưu ý**: quickstart cần cập nhật lại theo giao diện mới ở Phase 7 — bước 2 (chạm avatar) và bước 4 (nhóm "Chưa bình chọn") không còn đúng. Xem T053.

---

# ĐỢT 2 — Bám giao diện Zalo (2026-07-29)

Khách yêu cầu giao diện giống Zalo. Phạm vi chốt sau khi kiểm kê đủ **41 thành phần** trong 4 ảnh tham chiếu: làm **toàn bộ**, gồm cả chip thông báo, thêm phương án và bảng cài đặt.

**Có thay đổi backend**: một migration `V45`, ba endpoint mới. Thiết kế ở [plan.md](plan.md) mục "Thiết kế backend cho phần mới".

**Ba lỗi đọc ảnh của lần phân tích đầu đã sửa vào spec** — task bên dưới đã theo bản đúng: thẻ không có ảnh đại diện · ô chọn luôn tròn · màn chi tiết là trang trong cùng khung hộp thoại.

---

## Phase 7: Backend — dấu vết, thêm phương án, cài đặt

**Purpose**: Mọi thứ frontend cần đều phải có nguồn dữ liệu trước. Làm trước để tầng giao diện không phải chờ.

**⚠️ CRITICAL**: Chặn Phase 9 (chip) và Phase 10 (thêm phương án, cài đặt).

- [ ] T034 Tạo `chat-backend/src/main/resources/db/migration/V45__poll_events_and_settings.sql`: bảng `poll_events(id, poll_id, conversation_id, actor_id, action CHECK IN ('created','voted','shared'), created_at)` + index `(conversation_id, created_at)`; cột `polls.allow_add_options boolean NOT NULL DEFAULT false`; unique index `(poll_id, lower(btrim(text)))` trên `poll_options` chống trùng phương án
- [ ] T035 [P] Tạo `PollEventEntity` + `PollEventRepository` trong `chat-backend/src/main/java/com/example/chat/chat/poll/`, khuôn theo `MessagePinEventEntity`/`MessagePinEventRepository`
- [ ] T036 Phát dấu vết `created` trong `PollService.create` và `voted` trong `PollService.vote` (cùng giao dịch với việc ghi phiếu, để không có dấu vết mồ côi)
- [ ] T037 Phát dấu vết `shared` trong `ForwardService` khi tin được chuyển tiếp có `contentType = 'poll'` — dùng `PollEventRepository`, không đụng logic chuyển tiếp sẵn có
- [ ] T038 Thêm `GET /api/polls/events?conversationId=&from=&before=` vào `PollController` + `PollQueryService`, trả `List<PollEventDto>` theo cửa sổ thời gian, khuôn giống `GET /api/rooms/{roomId}/pins` (FR-058, FR-063)
- [ ] T039 Thêm `POST /api/polls/{id}/options` vào `PollController` + `PollService`: kiểm quyền thành viên, `allow_add_options`, bình chọn chưa đóng; trùng nội dung → 409 `OPTION_EXISTS`; quá 10 phương án → 400 `TOO_MANY_OPTIONS`; `position` = lớn nhất + 1 (FR-051, FR-052, FR-053)
- [ ] T040 Thêm `PATCH /api/polls/{id}/settings` nhận `{allowAddOptions?, closed?}`, chỉ người tạo gọi được → 403 `ACTION_FORBIDDEN` (FR-055, FR-056)
- [ ] T041 Bổ sung `allowAddOptions` vào `PollDtos.PollRef` và `PollQueryService.buildRef` để client biết có hiện mục "Thêm phương án" hay không
- [ ] T042 Phát realtime `poll.event` (dấu vết mới) và giữ nguyên `poll.updated` (snapshot) khi thêm phương án / đổi cài đặt
- [ ] T043 Bổ sung `PollControllerIT`: `@Nested "Thêm phương án"` (thành công · trùng nội dung 409 · vượt 10 phương án 400 · chưa bật cho phép 403 · bình chọn đã đóng 400) và `@Nested "Cài đặt bình chọn"` (người tạo đổi được · người khác 403 · đóng bình chọn qua settings). `@DisplayName` tiếng Việt, trace `// FR-0xx`
- [ ] T044 Bổ sung `PollControllerIT` `@Nested "Dấu vết bình chọn"`: tạo/bỏ phiếu/chuyển tiếp sinh đúng dấu vết; endpoint đọc lọc đúng theo cửa sổ `from`/`before`

**Checkpoint**: `./mvnw test -Dtest=PollControllerIT` xanh; ba endpoint mới gọi được bằng curl.

---

## Phase 8: Frontend — khung hộp thoại hai trang (tầng 2 + tầng 3)

**Goal**: Một khung hộp thoại, hai trang, hàng chân dùng chung — đúng kiến trúc trong ảnh 2 và ảnh 4.

**Independent Test**: Mở hộp thoại, chuyển qua lại giữa trang bỏ phiếu và trang chi tiết, hàng chân không nhấp nháy hay biến mất.

### Gỡ phần không còn dùng

- [ ] T045 Gỡ nhóm "Chưa bình chọn" khỏi `chat_frontend/lib/features/chat/widgets/poll_detail_sheet.dart`: bỏ `resolveNonVoters`, `kNonVotersGroupTitle`, nhánh `isNonVoters`; `PollDetailGroup.optionId` trở lại kiểu không cho null
- [ ] T046 Gỡ `_pollNonVotersOf` khỏi `chat_frontend/lib/features/chat/chat_screen.dart` và điểm gọi
- [ ] T047 Gỡ `GlobalKey` + `Scrollable.ensureVisible` (cuộn tới nhóm phương án) — lối vào mới là liên kết chung, không còn ngữ cảnh phương án
- [ ] T048 Gỡ các test về nhóm "Chưa bình chọn" và cuộn-tới-nhóm trong `poll_detail_sheet_test.dart`, giữ nguyên test sắp xếp / thứ tự / người đã rời nhóm

### Khung hai trang

- [ ] T049 Tạo `chat_frontend/lib/features/chat/widgets/poll_dialog_shell.dart`: khung giữ trạng thái trang hiện tại (`vote` | `detail`), header đổi theo trang (tiêu đề "Bình chọn" + `✕` ở trang bỏ phiếu; `‹` + "Chi tiết bình chọn" + `✕` ở trang chi tiết), **hàng chân cố định** gồm biểu tượng cài đặt · huỷ · xác nhận (FR-032, FR-049)
- [ ] T050 Trang bỏ phiếu: câu hỏi, "Tạo bởi {tên} · {thời điểm}" (FR-038), dòng kiểu chọn **có biểu tượng danh sách + đường kẻ ngăn** (FR-048)
- [ ] T051 Trang bỏ phiếu — danh sách phương án: **ô chọn tròn nằm ngoài khối, bên trái** cho cả chọn một lẫn chọn nhiều (FR-039); ô đã chọn là tròn đặc có tích trắng
- [ ] T052 Trang bỏ phiếu — **ảnh đại diện người bỏ phiếu bên trong khối phương án**, sát phải, trước cột số phiếu; cắt bớt theo bề rộng còn lại (FR-047, FR-013)
- [ ] T053 Trang bỏ phiếu — liên kết `N người tham gia · M lượt chọn ▸` mở trang chi tiết (FR-041, FR-011)
- [ ] T054 Trạng thái lựa chọn tạm: nút xác nhận vô hiệu hoá khi chưa đổi gì, huỷ trả về nguyên trạng (FR-040)
- [ ] T055 Gửi phiếu khi xác nhận qua `_votePoll` sẵn có; lỗi mạng → giữ hộp thoại, báo bằng `AppToast`
- [ ] T056 Trang chi tiết: chuyển `poll_detail_sheet.dart` thành nội dung trang trong khung (bỏ phần tự mở `showModalBottomSheet`/`showDialog`), danh sách **một cột**, ảnh đại diện 48px (FR-006)
- [ ] T057 Mở khung từ tầng 1 ở đúng trang: nút hành động → trang bỏ phiếu; liên kết số người → trang chi tiết, nút quay lại vẫn đưa về trang bỏ phiếu (FR-032a)
- [ ] T058 Giữ cập nhật realtime cho cả hai trang qua `ValueNotifier<Poll?>` đã có (FR-009)

### Thêm phương án + cài đặt

- [ ] T059 Mục "Thêm phương án" dưới danh sách phương án trong trang bỏ phiếu, chỉ hiện khi `allowAddOptions` bật và bình chọn chưa đóng (FR-050)
- [ ] T060 Ô nhập phương án mới + gọi `POST /api/polls/{id}/options` qua `poll_repository.dart`; lỗi trùng / quá giới hạn hiển thị bằng `AppToast` với thông điệp tiếng Việt rõ ràng (FR-053)
- [ ] T061 Bảng cài đặt mở từ biểu tượng bánh răng ở hàng chân: công tắc "Cho phép thành viên thêm phương án" + nút "Đóng bình chọn"; người không phải người tạo thấy dạng chỉ đọc (FR-054…FR-057)
- [ ] T062 [P] Test widget khung hai trang: chuyển trang giữ hàng chân, nút xác nhận mờ khi chưa đổi, huỷ không gọi API, ô chọn luôn tròn ở cả hai kiểu bình chọn, mục "Thêm phương án" ẩn khi chưa bật cho phép

---

## Phase 9: Frontend — thẻ bình chọn (tầng 1)

**Goal**: Thẻ trong khung chat khớp ảnh 1 và chỉ để xem.

**Independent Test**: Đặt ảnh 1 cạnh app — thứ tự thành phần và vị trí số phiếu trùng khớp; chạm bất cứ đâu trên thẻ không làm đổi phiếu.

- [ ] T063 Đổi `message_bubble_poll.dart` thành thẻ chỉ đọc: gỡ `InkWell` bỏ phiếu, `_onTapOption`, `onVote` (FR-030)
- [ ] T064 Bỏ chrome bong bóng cho tin bình chọn ở `message_bubble.dart`: không ảnh đại diện người gửi, không giờ gửi, không đuôi bong bóng; thẻ nền trắng bo 16px, rộng (FR-033)
- [ ] T065 Khối phương án: nền xám bo 12px, phương án đã chọn nền xanh nhạt + **tích tròn bên phải trong khối**; **số phiếu ngoài khối, canh phải** (FR-034, FR-035)
- [ ] T066 **Gỡ hàng ảnh đại diện khỏi thẻ** — danh tính chỉ xuất hiện từ tầng 2 trở đi (FR-036). Đây là chỗ sửa lại lỗi đọc ảnh của đợt trước
- [ ] T067 Liên kết `N người đã bình chọn ▸` ở đầu thẻ (**không kèm số lượt** — khác tầng 2), chưa ai bỏ phiếu → "Chưa có ai bình chọn ▸" vẫn chạm được (FR-001, FR-001c)
- [ ] T068 Dòng kiểu chọn ở tầng 1 là **chữ trơn, không biểu tượng** (FR-046)
- [ ] T069 Nút hành động chính full width viền xanh: "Bình chọn" / "Đổi lựa chọn" / vô hiệu hoá khi đã đóng (FR-037); gỡ nút "Đóng bình chọn" khỏi thẻ (đã chuyển vào bảng cài đặt)
- [ ] T070 [P] Viết lại `message_bubble_poll_test.dart` theo hành vi mới: thẻ **không bao giờ** gọi `onVote`; liên kết mở đúng trang chi tiết; nhãn nút đổi theo trạng thái; không có ảnh đại diện nào trên thẻ

---

## Phase 10: Frontend — menu hành động

- [ ] T071 Menu ngữ cảnh trên thẻ (nhấn giữ trên mobile, chuột phải / nút "…" trên desktop) đúng **bốn mục**: Bình chọn · Xem chi tiết · Ghim/Bỏ ghim bình chọn · Chia sẻ vào nhóm (FR-042, FR-045)
- [ ] T072 Nối mục ghim vào API ghim tin nhắn sẵn có, nhãn đổi theo trạng thái ghim hiện tại (FR-043)
- [ ] T073 Nối mục chia sẻ vào `POST /api/chat/messages/forward` với `recipientRoomIds` cho nhóm và `recipientUserIds` cho hội thoại riêng (FR-044)
- [ ] T074 [P] Test widget menu: đủ bốn mục, nhãn ghim đổi theo trạng thái, mục "Bình chọn" vô hiệu hoá khi bình chọn đã đóng

---

## Phase 11: Frontend — chip thông báo vòng đời

**Goal**: Bốn chip trong ảnh 1 hiển thị đúng và sống sót qua tải lại.

- [ ] T075 Tạo `chat_frontend/lib/features/chat/widgets/poll_event_chip.dart` theo khuôn `pin_event_chip.dart`: **nền trắng** bo tròn căn giữa (khác chip xám của sự kiện khác), biểu tượng theo loại, tên bình chọn in đậm, liên kết "Xem" (FR-059, FR-060)
- [ ] T076 Biểu tượng theo loại: cột biểu đồ xanh lá cho tạo/bỏ phiếu/chia sẻ, ghim cam cho ghim/bỏ ghim
- [ ] T077 Thêm `PollEvent` vào `chat_frontend/lib/data/models/poll.dart` và hàm đọc dấu vết vào `poll_repository.dart` (`GET /api/polls/events`)
- [ ] T078 Nạp dấu vết bình chọn khi mở hội thoại và khi kết nối lại, trộn vào dòng thời gian theo `createdAt` — cùng đường đã làm cho dấu vết ghim ở feature 025
- [ ] T079 **Lọc chip "đã bỏ phiếu" chỉ hiện khi `actorId == mình`** (FR-061); ba loại còn lại hiện cho mọi người (FR-062)
- [ ] T080 Chip ghim/bỏ ghim: dùng dấu vết ghim sẵn có, đổi câu chữ và biểu tượng khi tin được ghim là bình chọn (FR-064)
- [ ] T081 Liên kết "Xem" cuộn tới thẻ bình chọn tương ứng, dùng lại cơ chế nhảy-tới-tin-nhắn sẵn có
- [ ] T082 Nhận `poll.event` realtime trong `centrifugo_service.dart` + `chat_screen.dart`, chèn chip ngay không cần tải lại
- [ ] T083 [P] Test: chip "đã bỏ phiếu" của người khác **không** hiển thị; chip tạo/chia sẻ hiển thị cho mọi người; chip giữ đúng nền trắng

---

## Phase 12: Polish đợt 2

- [ ] T084 [P] Cập nhật `docs-app-chat/api.md`: ba endpoint mới (`GET /api/polls/events`, `POST /api/polls/{id}/options`, `PATCH /api/polls/{id}/settings`), trường `allowAddOptions` trong `PollRef`, sự kiện realtime `poll.event`, và **sửa mục chuyển tiếp** — tài liệu hiện thiếu `recipientRoomIds` dù backend đã hỗ trợ
- [ ] T085 [P] Cập nhật `docs-app-chat/roadmap.md` mục 026 cho đợt 2
- [ ] T086 Viết lại [quickstart.md](quickstart.md) theo giao diện ba tầng: bỏ bước chạm ảnh đại diện và bước nhóm "Chưa bình chọn"; thêm bước huỷ hộp thoại không đổi phiếu, chuyển trang bằng nút quay lại, thêm phương án, đổi cài đặt, và kiểm 4 chip (đặc biệt chip "đã bỏ phiếu" không hiện ở máy người khác)
- [ ] T087 Chạy `dart format .`, `flutter test`, `./mvnw verify` — đối chiếu đúng 4 lỗi `sticker_test.dart` có sẵn, không phát sinh lỗi mới
- [ ] T088 Đối chiếu từng ảnh tham chiếu trên cả màn hẹp và màn rộng, theo bảng kiểm kê 41 thành phần

---

## Dependencies

```
Phase 1 (T001)
      ↓
Phase 2 — Foundational (T002–T008)        ⟵ CHẶN mọi user story
      ├── Backend: T002 → T003 → T004
      └── Frontend: T005 → T006 → T007, và T008 song song được với nhánh backend
      ↓
Phase 3 — US1 (T009–T023)                 ⟵ MVP
      ├── Lớp phủ: T009 → T010 → T011 → T012 → T013 → T014
      ├── Lối vào: T015 → T016 → T017
      ├── Realtime: T018 → T019 → T020 → T021   (cần T013 xong)
      └── Test: T022, T023 (song song với nhau)
      ↓
Phase 4 — US2 (T024–T027)                 ⟵ cần T017 (props resolveVoters)
      ↓
Phase 5 — US3 (T028–T029)                 ⟵ độc lập, chỉ cần màn chi tiết tồn tại
      ↓
Phase 6 — Polish (T030–T033)
```

**Phụ thuộc giữa story**: US2 cần props `resolveVoters` do T017 (US1) đưa vào — không thể làm US2 trước US1. US3 chỉ cần màn chi tiết đã tồn tại. Cả ba đều kiểm thử độc lập được sau khi hoàn tất.

**Nhánh backend và frontend của Phase 2 chạy song song được** (khác ngôn ngữ, khác file) — nhưng T007 chỉ cho kết quả có nghĩa sau khi hiểu rõ hợp đồng thứ tự từ T002.

## Parallel Execution

Trong Phase 2:
- Nhóm A (backend): T002 → T003 → T004
- Nhóm B (frontend): T005 → T006 → T007 → T008

Trong Phase 3: T022 và T023 song song (khác file test).

Trong Phase 6: T030 và T031 song song (khác file tài liệu).

## Implementation Strategy

**MVP = Phase 1 + 2 + 3 (US1)** — dừng ở đây đã giao được toàn bộ giá trị chính: trả lời được "ai chọn phương án nào". US2 và US3 là cải thiện tăng dần, giao sau được mà không phải sửa lại US1.

**Thứ tự ưu tiên rủi ro**: T002–T004 (backend, nhỏ và độc lập) → T006–T007 (khoá quy tắc bằng unit test trước khi vẽ) → T015 + T022 (vùng chạm — chỗ dễ hỏng dữ liệu nhất). Ba cụm này xong là phần khó nhất đã qua.

## Tổng kết

| Phase | Story | Số task |
|---|---|---|
| 1 — Setup | — | 1 |
| 2 — Foundational | — | 7 |
| 3 — Lớp phủ chi tiết | US1 (P1) | 15 |
| 4 — Ảnh đại diện thật trên bubble | US2 (P2) | 4 |
| 5 — Số người / số lượt | US3 (P3) | 2 |
| 6 — Polish | — | 4 |
| **Đợt 1 — tổng** | | **33** (32 xong, còn T033 smoke tay) |
| 7 — Backend: dấu vết · thêm phương án · cài đặt | — | 11 |
| 8 — Frontend: khung hộp thoại hai trang | — | 18 |
| 9 — Frontend: thẻ bình chọn | — | 8 |
| 10 — Frontend: menu hành động | — | 4 |
| 11 — Frontend: chip thông báo | — | 9 |
| 12 — Polish đợt 2 | — | 5 |
| **Đợt 2 — tổng** | | **55** (T034–T088) |

## Dependencies đợt 2

```
Phase 7 — Backend (T034–T044)          ⟵ CHẶN Phase 8 (một phần), 10, 11
   T034 migration → T035 entity → T036/T037 phát dấu vết → T038 đọc
                  → T039 thêm phương án → T040 cài đặt → T041 DTO
                  → T043/T044 test
        ↓
Phase 8 — Khung hộp thoại hai trang (T045–T062)
   T045–T048 gỡ phần cũ  →  T049 khung  →  T050–T058 hai trang
                                        →  T059–T061 (cần T039/T040/T041)
        ↓
Phase 9 — Thẻ bình chọn (T063–T070)
        ↓
Phase 10 — Menu (T071–T074)      Phase 11 — Chip (T075–T083, cần T038/T042)
        ↓                                ↓
        └────────────┬───────────────────┘
                     ↓
             Phase 12 — Polish (T084–T088)
```

**Chạy song song được**: nhánh backend (Phase 7) và nhánh gỡ code cũ (T045–T048) không đụng nhau. Phase 11 (chip) độc lập với Phase 9/10 sau khi T038 xong.

**Thứ tự ưu tiên rủi ro đợt 2**:
1. **T034** migration — làm trước tiên, mọi thứ khác dựa lên nó.
2. **T045–T048** gỡ nhóm "Chưa bình chọn" và cuộn-tới-nhóm — xoá sạch trước khi vẽ lại, tránh re-skin thứ sắp bỏ.
3. **T049–T058** khung hai trang — phần khó nhất về mặt cấu trúc widget.
4. **T063 + T070** gỡ bỏ phiếu inline khỏi thẻ và viết lại test.

**⚠️ Cảnh báo cửa sổ gãy**: từ lúc gỡ bỏ phiếu inline khỏi thẻ (T063) đến lúc hộp thoại gửi được phiếu (T055), ứng dụng **không bỏ phiếu được**. Làm T049–T055 **trước** T063, hoặc gộp cả hai vào một lần commit.

**⚠️ Cảnh báo dữ liệu**: T034 thêm unique index trên `(poll_id, lower(btrim(text)))`. Nếu dữ liệu hiện có đã tồn tại phương án trùng tên trong cùng một bình chọn thì migration sẽ **thất bại**. Kiểm tra trước bằng truy vấn gom nhóm, và nếu có thì phải quyết định cách xử lý (đổi tên hay bỏ ràng buộc).
