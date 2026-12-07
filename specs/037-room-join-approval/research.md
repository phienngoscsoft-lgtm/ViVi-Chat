# Research — 037 Chế độ phê duyệt thành viên mới

Mỗi quyết định ghi theo: **Quyết định**, **Lý do**, **Phương án đã loại**.

## QĐ-1 — Lưu yêu cầu đang chờ ở bảng riêng `room_join_requests`

**Quyết định**: Bảng mới, khoá chính `(conversation_id, user_id)`, cột `requested_by`, `requested_at`. Chỉ lưu yêu cầu **đang chờ**. Duyệt, từ chối hay huỷ đều xoá hàng, không giữ lịch sử.

**Lý do**:
- Khoá chính theo cặp bảo đảm FR-016 (mỗi người tối đa một yêu cầu trong một nhóm) ngay ở tầng CSDL, không phụ thuộc vào việc service kiểm trước.
- Không có cột trạng thái nên không có "yêu cầu đã xử lý nằm lẫn với yêu cầu đang chờ". Mọi truy vấn đọc đều là "đang chờ", không phải nhớ lọc.
- Cùng hình dạng với `room_blocked_users` (V56). Ai đọc bảng này cũng đọc được bảng kia.

**Phương án đã loại**:
- *Thêm cột trạng thái `pending` vào `conversation_members`*: mọi truy vấn thành viên (danh sách hội thoại, quyền, kênh Centrifugo, đếm sĩ số, lịch sử 029) phải nhớ lọc thêm một điều kiện. Quên ở một chỗ là rò nhóm cho người chưa được duyệt, vi phạm FR-011.
- *Giữ lịch sử (status approved/rejected)*: spec không cần, và làm UNIQUE phức tạp hơn (partial index). Thêm sau được nếu cần kiểm toán.

## QĐ-2 — Cờ `require_member_approval` trên `room_settings`, DEFAULT true

**Quyết định**: Thêm cột `require_member_approval boolean NOT NULL DEFAULT true`. `ALTER TABLE ... ADD COLUMN ... DEFAULT true` tự điền `true` cho mọi hàng cũ (FR-002, SC-006). Nhóm không có hàng `room_settings` thì đường đọc trả entity mặc định, nên giá trị khởi tạo trong `RoomSettingsEntity` cũng phải là `true`.

**Lý do**: Plan 029 đã dự liệu đúng đường này ("thêm cờ thứ 8 = thêm một cột + một hằng"). Ba nơi mô tả bộ mặc định (migration, entity, `RoomSettings.defaults` phía FE) phải khớp nhau, như ghi chú của 029.

**Phương án đã loại**: Để cờ ở bảng riêng. Đây là một cấu hình nhóm như 7 cờ kia, cùng luồng đọc/ghi/realtime, tách ra thì nhân đôi đường đồng bộ.

## QĐ-3 — Ghi cấu hình từ bản app cũ không được đổi cờ phê duyệt (FR-005)

**Quyết định**: Trường `requireMemberApproval` trong `RoomSettingsDto` là `Boolean` **không** `@NotNull`. `null` nghĩa là giữ nguyên giá trị hiện tại. Response luôn có trường này.

**Lý do**: Bản app cũ ghi trọn bộ 7 cờ (`RoomSettings.toJson`), không biết cờ thứ 8. Nếu bắt buộc thì bản cũ nhận 400 khi gạt bất kỳ công tắc nào. Nếu coi thiếu là `false` thì một phó nhóm dùng bản cũ gạt "Ghim tin nhắn" sẽ âm thầm tắt phê duyệt, đúng loại nới quyền âm thầm mà 029 cấm.

**Phương án đã loại**: Tách endpoint riêng cho cờ phê duyệt. Làm lệch luồng ghi 7 cờ đã có, và FE mới vẫn phải ghi trọn bộ.

## QĐ-4 — Giữ nguyên `POST /members`, thêm `POST /member-additions` trả kết quả chi tiết

**Quyết định**:
- `POST /api/rooms/{id}/member-additions` (mới) trả `{ added, pendingUserIds, skippedUserIds }`. FE mới dùng endpoint này.
- `POST /api/rooms/{id}/members` (cũ) giữ đúng response `List<RoomMemberDto>` (chỉ những người vào thẳng), cùng đi qua một method service. Đánh dấu deprecated trong `api.md`.

**Lý do**: Bản cũ ép response thành `List<dynamic>` (`room_repository.dart`). Đổi hình dạng thì trưởng/phó nhóm dùng bản cũ thêm người thành công nhưng thấy toast lỗi. Người dùng thật đang cầm bản Windows/Android cũ.

**Phương án đã loại**:
- *Đổi hình dạng response của endpoint cũ*: vỡ bản cũ như trên.
- *Giữ endpoint cũ và để FE mới tự suy ai đang chờ bằng cách gọi thêm GET join-requests*: hai request cho một thao tác, và có race giữa hai lần gọi.

## QĐ-5 — Phân nhánh "vào thẳng hay chờ duyệt" nằm trong service, theo vai trò lúc gọi

**Quyết định**: `RoomMembershipService.addMembers` đổi `verifyAdmin` → `verifyMembership`, rồi chọn đường:

| Người gọi | Cờ phê duyệt | Đường đi |
|---|---|---|
| Trưởng/phó nhóm | bất kỳ | vào thẳng (FR-008a) |
| Thành viên thường | tắt | vào thẳng (FR-008) |
| Thành viên thường | bật | tạo yêu cầu chờ (FR-008) |

Vai trò và cờ đều đọc tại thời điểm gọi, nên đổi công tắc giữa chừng (US2 kịch bản 3) cho kết quả theo trạng thái mới nhất mà không phải xử lý riêng.

Với thành viên thường, ở cả hai đường, người bị chặn khỏi nhóm và tài khoản đã khoá bị **bỏ qua** (vào `skippedUserIds`), không làm hỏng cả lô (FR-017, FR-020). Trưởng/phó nhóm giữ hành vi cũ: thêm người bị chặn thì bỏ chặn và thêm thẳng.

**Lý do bỏ qua thay vì từ chối cả lô**: Báo lỗi cả lô khi có người bị chặn thì thành viên chỉ cần bỏ bớt từng người là dò ra ai bị chặn, vi phạm FR-017. Bỏ qua và báo con số chung ("N người không thể thêm") không lộ lý do.

## QĐ-6 — Tách `RoomMemberAdmission`: một đường duy nhất đưa người vào nhóm

**Quyết định**: Trích phần "ghi thành viên + tin hệ thống + sự kiện `room.member_added` / `room.joined` + ghép lại tên nhóm tự động" từ `addMembers` ra component `RoomMemberAdmission`. Hai nơi gọi: thêm thẳng (`RoomMembershipService`) và duyệt (`RoomJoinRequestService`).

**Lý do**: Duyệt phải cho kết quả y hệt thêm thẳng (FR-012: xuất hiện trong danh sách hội thoại, nhận push). Chép lại khối publish thì hai đường sẽ lệch nhau ở lần sửa đầu tiên. Đây là nhu cầu thứ hai thật (nguyên tắc IV), không phải abstraction phòng hờ.

`RoomMemberAdmission.admit` cũng xoá yêu cầu đang chờ của những người vừa vào nhóm. Nhờ vậy trưởng nhóm thêm thẳng một người đang chờ thì hàng chờ tự sạch.

## QĐ-7 — Chống xử lý hai lần bằng DELETE có đếm hàng

**Quyết định**: Duyệt/từ chối bắt đầu bằng `DELETE FROM room_join_requests WHERE conversation_id = ? AND user_id = ?`. Xoá được 0 hàng thì trả 409 `JOIN_REQUEST_ALREADY_HANDLED` (FR-015).

**Lý do**: Hai quản trị viên cùng bấm thì DELETE của người sau chờ khoá hàng của người trước, xong thấy 0 hàng. Không cần `SELECT ... FOR UPDATE` hay khoá mức ứng dụng. Thêm thẳng và duyệt cùng lúc cũng được tuần tự hoá như vậy vì cả hai đều xoá cùng hàng (QĐ-6).

Duyệt kiểm sĩ số và trạng thái tài khoản **trước** khi xoá (FR-019, FR-020). Bị từ chối vì nhóm đầy thì transaction rollback, yêu cầu còn nguyên.

Tạo yêu cầu dùng `INSERT ... ON CONFLICT DO NOTHING`. Hai thành viên cùng đề xuất một người thì cả hai đều thấy người đó "đang chờ", yêu cầu gốc giữ người đề xuất đầu tiên.

## QĐ-8 — Mọi thành viên đọc được danh sách chờ, chỉ quản trị viên duyệt/từ chối

**Quyết định**: `GET /api/rooms/{id}/join-requests` mở cho mọi thành viên. Duyệt/từ chối chỉ trưởng/phó nhóm.

**Lý do**: Màn thêm thành viên của thành viên thường cần biết ai đang chờ để đánh dấu "Đang chờ duyệt" (FR-008c). Nội dung (ai đề xuất ai) không nhạy cảm trong một ứng dụng nội bộ, nơi mọi thành viên đã thấy toàn bộ danh sách thành viên. FR-009 nói về *giao diện* (dải báo, số đếm), không nói về quyền đọc. Sự kiện realtime đi trên kênh nhóm vốn mọi thành viên đều nghe, nên giấu REST cũng chẳng giấu được gì.

**Phương án đã loại**: Tách hai endpoint (quản trị viên thấy đầy đủ, thành viên chỉ thấy danh sách userId): thêm một contract mà không bảo vệ thêm được gì.

## QĐ-9 — Sự kiện realtime: tái dùng `RoomManagementEvent` phía FE

**Quyết định**: Hai sự kiện mới trên kênh `chat:room:{id}`:
- `room.join_request.created` — `{roomId, userId, requestedBy, at}`
- `room.join_request.resolved` — `{roomId, userId, outcome: approved|rejected|cancelled, at}`

Phía FE thêm hai type này vào nhánh parse `RoomManagementEvent`, kèm getter `isJoinRequestChange`. Global listener gặp loại này thì **chỉ** invalidate `roomJoinRequestsProvider` rồi dừng. `chat_screen` bỏ qua.

**Lý do**: Thêm một lớp `ChatEvent` mới làm `switch` trong `chat_screen.dart` mất tính vét cạn (bẫy đã gặp ở 022 và 029). Tái dùng lớp sẵn có tránh được. Nhánh dừng sớm tránh việc mỗi đề xuất kéo theo nạp lại info, thành viên và đồng bộ danh sách hội thoại cho mọi người trong nhóm.

Duyệt phát thêm `room.member_added` (qua `RoomMemberAdmission`) nên mọi màn đang xem thành viên tự cập nhật như khi thêm thẳng.

## QĐ-10 — Người được đề xuất không nhận gì cho tới lúc duyệt

**Quyết định**: Tạo yêu cầu KHÔNG phát gì lên `system:<userId>` của người được đề xuất. Chỉ khi duyệt, `RoomMemberAdmission` mới phát `room.joined` (kéo theo push "bạn được thêm vào nhóm" qua `RoomJoinedPushHandler` sẵn có).

**Lý do**: FR-011. Kênh nhóm chỉ thành viên mới subscribe được (token Centrifugo kiểm membership), nên người đang chờ không nghe được sự kiện `room.join_request.*`.

## QĐ-11 — Nội dung tin hệ thống khi duyệt

**Quyết định**: `<@approver> đã duyệt <@user> vào nhóm theo đề xuất của <@proposer>`. Thiếu người đề xuất (tài khoản đã xoá, `requested_by` null) thì bỏ vế sau.

**Lý do**: FR-012 yêu cầu nêu đủ ba người. Lưu tham chiếu `<@id>` như mọi tin hệ thống thành viên khác, để tên hiển thị luôn là tên hiện tại (`MentionUtils`).

## QĐ-12 — Dọn yêu cầu khi chặn và khi giải tán

**Quyết định**:
- `blockMember` xoá yêu cầu của người bị chặn và phát `room.join_request.resolved` với `outcome=cancelled` (FR-018).
- `RoomDissolveCleanup.purge` xoá mọi yêu cầu của nhóm. Giải tán là xoá mềm nên `ON DELETE CASCADE` không kích hoạt.

## QĐ-13 — Giao diện

- **Công tắc**: thay `_UnavailableRow('Chế độ phê duyệt thành viên mới')` bằng `_SwitchRow` ghi cờ `requireMemberApproval`.
- **Mục "Duyệt thành viên (N)"** ngay dưới công tắc. Hiện khi cờ bật HOẶC còn yêu cầu (FR-014), mở subview `RoomJoinRequestsView` qua `roomJoinRequestsOpenProvider`, cùng cơ chế với `RoomBlockedView`.
- **Dải báo** `RoomJoinRequestBanner` trong khung chat, cạnh `AppointmentAlertBanner`. Chỉ quản trị viên, chỉ khi N>0. Chạm vào thì mở panel thông tin ở subview duyệt (wide) hoặc push `/chat/{id}/info` với cùng các cờ subview (mobile).
- **Nút "Thêm thành viên"** mở cho mọi thành viên ở cả 3 lối vào (quick actions, danh sách thành viên dạng panel, màn thành viên mobile).
- **Màn thêm thành viên** nạp thêm danh sách chờ, đánh dấu "Đang chờ duyệt" và khoá chọn. Sau khi gửi, toast dựng từ kết quả bằng một hàm thuần để test được.

## QĐ-14 — Không đụng Centrifugo, không đụng push handler

Không đổi cấu hình Centrifugo, không thêm push handler mới. Hai sự kiện mới chỉ đi kênh nhóm, và `OutboxService` phát sự kiện không có push handler nào khớp thì bỏ qua như các sự kiện `room.member_*` khác.
