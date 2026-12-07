# Feature Specification: Xuất / xoá dữ liệu người dùng

**Feature Branch**: `045-user-data-export-erase` | **Created**: 2026-12-07 | **Status**: Implemented

**Input**: "Admin xuất lịch sử chat + tệp của một người ra file zip, và xoá dữ liệu cá nhân khi nhân viên nghỉ việc."

## User Scenarios & Testing

### User Story 1 - Xuất dữ liệu để bàn giao (P1)
Admin chọn "Xuất dữ liệu" ở một nhân viên → app tải về `vivichat-<tên>.zip` gồm `profile.json`, lịch sử mọi hội thoại người
đó tham gia (dạng văn bản đọc được, giờ Việt Nam, tin của mọi thành viên, bỏ tin đã xoá, tin thu hồi ghi rõ) và các tệp
chính người đó đã gửi.

**Acceptance**: ZIP đúng nội dung; chỉ tệp của chính người đó; có nhật ký `USER_DATA_EXPORTED`; người thường bị 403;
link tải sống 5 phút, link giả/hết hạn → 401.

### User Story 2 - Xoá dữ liệu cá nhân (P1)
Với tài khoản ĐÃ KHOÁ, admin chọn "Xoá dữ liệu cá nhân": hồ sơ thành "Người dùng đã xoá" (tên, phòng ban, chức danh, email,
ảnh đại diện, ảnh bìa xoá; tên đăng nhập đổi thành `deleted_…`), xoá 2FA và máy nhận thông báo. Tuỳ chọn xoá cả mọi tin +
tệp người đó đã gửi (mặc định GIỮ tin làm hồ sơ công việc).

**Acceptance**: tài khoản còn hoạt động → 400 `USER_MUST_BE_DEACTIVATED`; giữ tin → tin còn; xoá tin → chỉ tin của người đó
mất; nhật ký `USER_DATA_ERASED`.

### Edge Cases
- Tệp mất trên storage → bản xuất vẫn hoàn tất, ghi chú tệp không đọc được.
- Bản xuất lớn → ghi theo luồng, không nạp vào RAM.
- Tài khoản LDAP bị xoá dữ liệu mà vẫn còn trong AD → lần đăng nhập sau tạo tài khoản mới (cần gỡ khỏi nhóm AD).
- Nhật ký kiểm toán cũ vẫn giữ tên tại thời điểm ghi (mục đích truy vết bảo mật).

## Requirements
- **FR-001**: `POST /api/users/{id}/data-export` (admin) → link `/api/data-exports/{token}` ký ngắn hạn, khoá riêng.
- **FR-002**: `GET /api/data-exports/{token}` không cần đăng nhập, trả `application/zip` theo luồng.
- **FR-003**: `POST /api/users/{id}/erase {deleteSentMessages}` (admin, chỉ tài khoản đã khoá).
- **FR-004**: Xoá tin đi qua `MessagePurgeService` + `AttachmentReferenceCleaner`.
- **FR-005**: Cả hai thao tác ghi nhật ký kiểm toán.

## Success Criteria
- **SC-001**: Admin có bản bàn giao của một nhân viên trong 2 thao tác.
- **SC-002**: Sau khi xoá, không còn họ tên / email / ảnh của người đó trong hồ sơ.

## Assumptions
- Chỉ admin thực hiện (người dùng tự xuất dữ liệu của mình — để sau).
- Không xoá tin trong nhóm của người khác trích dẫn lại nội dung (bản sao trong trích dẫn được giữ).
