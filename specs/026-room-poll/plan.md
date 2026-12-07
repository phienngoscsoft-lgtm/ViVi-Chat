# Implementation Plan: Màn chi tiết bình chọn trong nhóm chat

**Branch**: `026-room-poll` | **Date**: 2026-07-29 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/026-room-poll/spec.md`

## Summary

Tính năng bình chọn đã chạy đủ (tạo, bỏ phiếu, realtime, thanh tỉ lệ) từ feature 012. Thứ duy nhất còn thiếu là trả lời câu hỏi *"ai đã chọn phương án nào"*: hàng ảnh đại diện dưới mỗi phương án hiện là hình người chung chung suy từ `userId`, không có tên, không chạm được, và không có màn nào xem đầy đủ.

Cách tiếp cận: **dựng một lớp hiển thị mới trên dữ liệu đã có, gần như không đụng vào backend.**

Khảo sát (xem [research.md](research.md)) cho thấy toàn bộ dữ liệu cần thiết đã nằm sẵn trong bộ nhớ client — `voterIds` đầy đủ trong payload bình chọn, `_roomMembers` (tên + ảnh) đã nạp khi mở nhóm. Vì vậy công việc gom về bốn nhóm:

1. **Backend — một dòng đảm bảo thứ tự.** `voterIds` hiện trả về không có `ORDER BY`, thứ tự đổi ngẫu nhiên giữa các lần gọi. Thêm sắp xếp theo thời điểm bỏ phiếu. Đây là thay đổi backend **duy nhất**.
2. **Frontend — lớp phủ "Chi tiết bình chọn" mới**, gom người theo phương án, sắp giảm dần, lưới 2 cột, kèm nhóm "Chưa bình chọn" ở cuối.
3. **Frontend — nâng hàng ảnh đại diện trên bubble** thành ảnh thật và biến nó thành lối vào lớp phủ, tách bạch khỏi vùng chạm bỏ phiếu.
4. **Frontend — nối realtime cho lớp phủ đang mở** qua một `ValueNotifier`.

Không migration. Không bảng mới. Không endpoint mới. Không đổi hình dạng JSON.

## Technical Context

**Language/Version**: Java 17 (backend) · Dart 3.x / Flutter 3.11+ (frontend)

**Primary Dependencies**: Spring Boot 3.3.5, Spring Data JPA, PostgreSQL · Riverpod, `package:http`, package `centrifuge`. **Không thêm phụ thuộc mới ở cả hai phía.**

**Storage**: PostgreSQL — `polls`, `poll_options`, `poll_votes` (migration `V42__poll.sql`) **dùng nguyên trạng**; cột `poll_votes.created_at` lần đầu được dùng làm khoá sắp xếp

**Realtime**: Centrifugo v6, sự kiện `poll.updated` mang full snapshot poll — **đã tồn tại, không sửa**

**Testing**: JUnit 5 + MockMvc + AssertJ + Testcontainers Postgres (`PollControllerIT`) · `flutter test` + mocktail

**Target Platform**: Web (Chrome), Android, iOS, desktop — một codebase Flutter

**Project Type**: Web application (backend Spring Boot + frontend Flutter), kiến trúc 3 thành phần sẵn có

**Performance Goals**: lớp phủ hiện nội dung < 1s với 200 người bỏ phiếu (SC-002, đạt hiển nhiên vì không gọi mạng — research R2); cập nhật realtime < 3s (SC-003); cuộn ≥ 55 fps với 200 người (SC-006)

**Constraints**:
- **Không gọi thêm API khi mở lớp phủ** — nếu không sẽ tái lập đúng vấn đề N+1 mà code hiện tại cố tránh (research R3)
- **Không đổi hình dạng payload `PollRef`** — client cũ đang chạy phải tiếp tục hoạt động (contract [poll-voter-order.md](contracts/poll-voter-order.md))
- **Chạm hàng ảnh đại diện không được đổi phiếu** — hàng này đang nằm *bên trong* `InkWell` bỏ phiếu; đây là rủi ro hỏng dữ liệu, không chỉ hỏng UI (research R9)
- **`List.sort` của Dart không ổn định** — thứ tự gốc phải nằm trong hàm so sánh, không được dựa vào thuật toán (research R6)

**Thuật ngữ**: "màn chi tiết bình chọn" là tên tính năng người dùng thấy; "lớp phủ" trong các artifact thiết kế chỉ cơ chế hiển thị của chính nó (bottom sheet / dialog). Hai từ nói về cùng một thứ.

**Scale/Scope**: 2 file backend (`PollVoteRepository`, `PollQueryService`) + 1 file test; 1 file frontend mới + 3 file frontend sửa + 2 file test; trần thiết kế ~500 người bỏ phiếu mỗi bình chọn (research R8)

## Constitution Check

*GATE: Phải pass trước Phase 0. Đã re-check sau Phase 1 design.*

| Nguyên tắc | Đánh giá | Ghi chú |
|---|---|---|
| **I. Code dễ đọc** | ✅ PASS | Quy tắc dựng nhóm tách thành hàm thuần có tên (`buildPollDetailGroups`), test được không cần widget. Số cột lưới, số ảnh tối đa trên bubble đưa lên hằng số có tên. Hàm so sánh sắp xếp tách riêng, có comment "vì sao" cho khoá phụ. |
| **II. Module theo nghiệp vụ** | ✅ PASS | Backend: thay đổi nằm gọn trong `chat/poll/`, đúng tầng — thứ tự đọc dữ liệu thuộc Repository, không rò lên Service. Frontend: view-model + widget nằm trong `features/chat/widgets/`; widget **không** tự tra `RoomMember` mà nhận hàm resolve từ `chat_screen`, giữ hướng phụ thuộc một chiều. |
| **III. Dễ mở rộng** | ✅ PASS | Lớp phủ là module độc lập, xoá được bằng cách gỡ một lời gọi. Không đụng vào logic bỏ phiếu đang chạy đúng. Không hard-code cấu hình. |
| **IV. Không over-engineer** | ✅ PASS | Không thêm phụ thuộc, không thêm provider Riverpod, không thêm endpoint. `PollVoter` tách khỏi `ReactionUser` có lý do cụ thể (data-model mục 3), không phải tách cho đẹp. Từ chối `scrollable_positioned_list` và lười hoá danh sách vì quy mô chưa cần (research R7, R8). |
| **V. Bảo mật** | ✅ PASS | Không secret mới, không endpoint mới nên không có bề mặt tấn công mới. Danh tính người bỏ phiếu vốn đã công khai với thành viên hội thoại (không đổi mô hình quyền). Không log nội dung bình chọn hay danh sách người. |
| **VI. Test ở biên (NON-NEGOTIABLE)** | ✅ PASS | Thay đổi backend đổi hành vi quan sát được qua HTTP → có `@Nested` mới trong `PollControllerIT` với `@DisplayName` tiếng Việt, trace `// FR-007a`. Frontend có test cho quy tắc dựng nhóm, nhóm "Chưa bình chọn", trạng thái rỗng, và **hồi quy chạm-avatar-không-đổi-phiếu**. |
| **VII. Vietnamese-first** | ✅ PASS | Spec artifact, `@DisplayName`, chuỗi giao diện ("Chưa bình chọn", "Người dùng đã rời nhóm", "Bạn") đều tiếng Việt; định danh code tiếng Anh. |

**Kết quả**: PASS, không có violation → **Complexity Tracking để trống.**

**Re-check sau Phase 1**: thiết kế cuối không phát sinh vi phạm mới. Điểm từng nghi ngờ — widget cần biết `RoomMember` (vi phạm hướng phụ thuộc) — đã được giải bằng hai hàm resolve truyền từ `chat_screen` (contract [poll-detail-ui.md](contracts/poll-detail-ui.md)).

## Project Structure

### Documentation (this feature)

```text
specs/026-room-poll/
├── plan.md                        # File này
├── spec.md                        # 28 FR, 6 SC, 5 clarification
├── research.md                    # R1–R11: quyết định kỹ thuật + phương án loại bỏ
├── data-model.md                  # Dữ liệu đã có + view-model mới + quy tắc dựng nhóm
├── quickstart.md                  # 14 bước smoke thủ công
├── contracts/
│   ├── poll-voter-order.md        # Đảm bảo thứ tự voterIds (backend)
│   └── poll-detail-ui.md          # Hợp đồng lớp phủ + thay đổi bubble (frontend)
├── checklists/requirements.md     # Checklist chất lượng spec — đã pass
└── tasks.md                       # Phase 2 (/speckit-tasks — chưa tạo)
```

### Source Code (repository root)

```text
chat-backend/src/main/java/com/example/chat/chat/poll/
├── PollVoteRepository.java        # SỬA — đổi findByPollId thành bản có ORDER BY
└── PollQueryService.java          # SỬA — gọi method mới (1 dòng)

chat-backend/src/test/java/com/example/chat/chat/poll/
└── PollControllerIT.java          # SỬA — thêm @Nested "Thứ tự người bỏ phiếu"

chat_frontend/lib/features/chat/widgets/
├── poll_detail_sheet.dart         # MỚI — PollVoter, PollDetailGroup,
│                                  #        buildPollDetailGroups(), showPollDetail()
├── message_bubble_poll.dart       # SỬA — ảnh đại diện thật, vùng chạm tách,
│                                  #        dòng "Chưa có ai bình chọn"
└── message_bubble.dart            # SỬA — truyền props mới xuống bubble poll

chat_frontend/lib/features/chat/
└── chat_screen.dart               # SỬA — resolveVoters/resolveNonVoters,
                                   #        _openPollDetail notifier, wiring

chat_frontend/test/features/chat/widgets/
├── poll_detail_sheet_test.dart    # MỚI — quy tắc nhóm/sắp xếp/rỗng/đã rời nhóm
└── message_bubble_poll_test.dart  # MỚI — hồi quy chạm-avatar-không-đổi-phiếu

docs-app-chat/api.md               # SỬA — ghi đảm bảo thứ tự voterIds
docs-app-chat/roadmap.md           # SỬA — đánh dấu feature
```

**Structure Decision**: Giữ nguyên bố cục sẵn có, không tạo thư mục mới. Backend đi theo package-theo-nghiệp-vụ (`chat/poll/`); frontend đặt lớp phủ cạnh các widget chat khác, đúng chỗ `reaction_users_sheet.dart` đang nằm — cùng loại nội dung (danh sách người trong ngữ cảnh một tin nhắn) thì cùng chỗ.

## Thứ tự triển khai đề xuất

Sắp theo mức độ rủi ro giảm dần, mỗi bước tự kiểm chứng được:

1. **Backend thứ tự** — nhỏ, độc lập, mở khoá cho SC-005. Làm trước để frontend có dữ liệu tất định mà kiểm tra.
2. **Hàm dựng nhóm + test** (`buildPollDetailGroups`) — hàm thuần, không cần widget, chốt toàn bộ quy tắc FR-003/005/007a/007b/015b/017/018 bằng unit test trước khi vẽ gì.
3. **Lớp phủ** — dựng UI trên hàm đã được test.
4. **Bubble** — ảnh đại diện thật + lối vào. Đây là chỗ dễ gây hồi quy nhất (research R9), làm sau cùng khi đã có lớp phủ để kiểm chứng ngay.
5. **Realtime** — nối `ValueNotifier`, kiểm bằng bước 5 của [quickstart.md](quickstart.md).
6. **Tài liệu + smoke thủ công**.

## Đợt 2 — bám giao diện Zalo (2026-07-29)

Khách yêu cầu giao diện giống Zalo. Ảnh tham chiếu cho thấy Zalo tách **ba tầng** thay vì một: thẻ chỉ đọc trong khung chat → hộp thoại bỏ phiếu có nút xác nhận → màn chi tiết. Toàn bộ đợt 2 là **frontend thuần** — không endpoint mới, không schema mới, không sửa gì ở backend.

**Bốn quyết định thiết kế của đợt 2:**

1. **Bỏ phiếu chuyển từ inline sang hộp thoại có xác nhận.** Hệ quả tốt ngoài dự kiến: rủi ro lớn nhất của đợt 1 (chạm nhầm hàng ảnh đại diện làm đổi phiếu — research R9) **biến mất hoàn toàn**, vì thẻ trong khung chat không còn bỏ phiếu được. Test hồi quy `message_bubble_poll_test.dart` phải viết lại theo hướng "thẻ không gọi `onVote` trong mọi trường hợp".

2. **Lối vào màn chi tiết đổi từ hàng ảnh đại diện sang liên kết chữ.** Kéo theo bỏ FR-001a (cuộn sẵn tới nhóm của phương án vừa chạm) vì liên kết chung không mang ngữ cảnh phương án nào. Gỡ luôn `GlobalKey` + `Scrollable.ensureVisible` (research R7) — đơn giản hoá được một mảng code.

3. **Bỏ nhóm "Chưa bình chọn".** Zalo không có; khách chốt bỏ. Xoá `resolveNonVoters`, `kNonVotersGroupTitle` và các test tương ứng. `buildPollDetailGroups` giữ nguyên phần lõi (lọc, sắp xếp, đưa mình lên đầu) — đây là chỗ giá trị nhất của đợt 1 và không bị ảnh hưởng.

4. **Giữ "Đóng bình chọn" dù ảnh Zalo không có.** Khả năng này đã tồn tại trong sản phẩm; bỏ đi là làm mất tính năng đang chạy. Chuyển từ nút trên thẻ vào menu ngữ cảnh (FR-045).

**Ghim và chia sẻ dùng lại hạ tầng sẵn có**: ghim = API ghim tin nhắn của feature 025 tác động lên tin nhắn chứa bình chọn; chia sẻ = `POST /api/chat/messages/forward` (đã hỗ trợ `recipientRoomIds`, tức chia sẻ vào nhóm chạy được ngay). Không có logic riêng cho bình chọn.

### Sửa lại sau khi đọc kỹ ảnh (2026-07-29, đợt sửa 2)

Ba điểm tôi đọc sai ảnh ở lần phân tích đầu, nay đã sửa vào spec:

| Đọc sai lần đầu | Ảnh thực tế | FR đã sửa |
|---|---|---|
| Ảnh đại diện người bỏ phiếu nằm trên thẻ ở khung chat | Thẻ **không có** ảnh đại diện; chúng chỉ có trong hộp thoại bỏ phiếu | FR-036, FR-047 |
| Ô chọn vuông khi bình chọn cho chọn nhiều | **Luôn tròn**, kể cả bình chọn cho chọn nhiều | FR-039 |
| Màn chi tiết là lớp phủ chồng lên hộp thoại | Là **trang trong cùng khung hộp thoại** — hàng chân (cài đặt · huỷ · xác nhận) vẫn nguyên ở ảnh 4 | FR-032, FR-032a |

Điểm thứ ba là khác biệt kiến trúc thật: widget phải là **một khung, hai trang** (chuyển trang bằng nút quay lại), không phải hai `showDialog` chồng nhau. Cách dựng: một `StatefulWidget` giữ trạng thái trang hiện tại, thân đổi giữa trang bỏ phiếu và trang chi tiết, header và hàng chân dùng chung.

### Thiết kế backend cho phần mới

Ba nhóm chức năng mới cần máy chủ. Nguyên tắc chung: **bám đúng khuôn đã có của feature 025** thay vì phát minh cơ chế mới.

**1. Dấu vết vòng đời bình chọn → bảng `poll_events`**

Nhân bản thiết kế `message_pin_events` (V4) đã chứng minh chạy tốt:

```
poll_events(id, poll_id, conversation_id, actor_id,
            action ∈ ('created','voted','shared'), created_at)
```

Chỉ ba hành động, **không có `pinned`/`unpinned`** — chip ghim lấy thẳng từ `message_pin_events` sẵn có, client chỉ đổi cách hiển thị khi tin được ghim là bình chọn (FR-064). Đây là chỗ tiết kiệm được nhiều nhất: không nhân đôi dấu vết ghim, không phải móc `PinService` vào `poll`.

- `created` — phát trong `PollService.create`.
- `voted` — phát trong `PollService.vote`. Lưu đầy đủ, **client lọc chỉ hiện của chính mình** (FR-061). Không lọc ở máy chủ vì danh tính người bỏ phiếu vốn đã công khai qua `voterIds`; lọc ở máy chủ chỉ thêm nhánh mà không thêm bảo mật.
- `shared` — phát trong `ForwardService` khi tin được chuyển tiếp có `contentType = 'poll'`.

Đọc qua `GET /api/polls/events?conversationId=…&from=…&before=…`, khuôn cửa sổ giống `GET /api/rooms/{roomId}/pins`. Realtime: `poll.event` trên kênh hội thoại.

**2. Thêm phương án → `POST /api/polls/{id}/options`**

- Quyền: thành viên hội thoại, và `polls.allow_add_options = true`, và bình chọn chưa đóng.
- Chống trùng: so sánh nội dung đã chuẩn hoá (bỏ khoảng trắng thừa, không phân biệt hoa thường) → 409 `OPTION_EXISTS`.
- Giới hạn: tổng phương án ≤ 10 như lúc tạo → 400 `TOO_MANY_OPTIONS`.
- `position` = lớn nhất hiện tại + 1 (FR-052).
- Đua ghi hai người thêm cùng lúc: ràng buộc unique trên `(poll_id, lower(btrim(text)))` để lớp dữ liệu chặn, không dựa vào kiểm tra trong ứng dụng.

**3. Cài đặt bình chọn → `PATCH /api/polls/{id}/settings` + cột mới**

`polls.allow_add_options boolean NOT NULL DEFAULT false`. Endpoint chỉ người tạo gọi được, nhận `{allowAddOptions?, closed?}` — gộp luôn việc đóng bình chọn vào đây (FR-056) nên menu ngữ cảnh giữ đúng bốn mục như ảnh.

> **Giả định cần xác nhận với khách**: ảnh chỉ cho thấy biểu tượng bánh răng, không cho thấy bảng cài đặt mở ra gồm gì. Tôi đề xuất hai mục (cho phép thêm phương án · đóng bình chọn) vì đó là hai thứ *đã có chỗ dựa trong dữ liệu*. Nếu khách muốn thêm mục khác (ẩn danh, hạn chót…) thì phải bổ sung cột và nằm ngoài phạm vi hiện tại.

**Migration**: một file `V45__poll_events_and_settings.sql` gồm bảng `poll_events`, cột `allow_add_options`, và ràng buộc unique chống trùng phương án.

## Complexity Tracking

> Không có violation Constitution Check → để trống.

## Điểm cần người dùng quyết trước khi sang `/speckit-tasks`

**FR-016 (emoji cờ vùng lãnh thổ) không thực hiện được trong phạm vi feature này.** Ứng dụng render emoji bằng font của hệ điều hành; cờ vùng lãnh thổ (🏴 England/Scotland/Wales) dùng tag-sequence mà Segoe UI Emoji trên Windows không hỗ trợ — chính là lỗi nhìn thấy trong ảnh Zalo tham chiếu. Sửa được thì phải nhúng font emoji màu (~10 MB, ảnh hưởng toàn ứng dụng) hoặc dựng bộ ảnh emoji đầy đủ — cả hai đều là quyết định vượt khỏi feature này.

Đề xuất: hạ FR-016 thành "hiển thị nhất quán với phần còn lại của ứng dụng" và tách việc xử lý emoji toàn cục ra đề mục riêng. Chi tiết: [research.md](research.md) R10.
