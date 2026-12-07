# Feature Specification: Xác thực 2 lớp (TOTP)

**Feature Branch**: `043-two-factor-auth`

**Created**: 2026-12-07

**Status**: Implemented

**Input**: "Mã OTP 6 số từ app Google Authenticator/Microsoft Authenticator, kèm mã dự phòng; admin có thể bắt buộc."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Tự bật 2FA (Priority: P1)

Người dùng mở "Xác thực 2 lớp" trong menu tài khoản, quét mã QR bằng app Authenticator (hoặc gõ khoá tay), nhập mã 6 số
đầu tiên để xác nhận, rồi nhận 10 mã dự phòng hiện đúng một lần.

**Acceptance Scenarios**:
1. **Given** chưa bật, **When** thiết lập và nhập đúng mã, **Then** 2FA bật, hiện 10 mã dự phòng, nhật ký có `TWO_FACTOR_ENABLED`.
2. **Given** đang thiết lập, **When** nhập sai mã, **Then** báo sai, 2FA vẫn tắt.

### User Story 2 - Đăng nhập 2 bước (Priority: P1)

Người đã bật 2FA đăng nhập đúng mật khẩu → app hỏi mã 6 số (hoặc mã dự phòng) → đúng mới vào.

**Acceptance Scenarios**:
1. **Given** bật 2FA, **When** đúng mật khẩu, **Then** chưa có phiên; **When** nhập đúng mã, **Then** vào app.
2. **Given** sai mã, **Then** từ chối, nhật ký có `LOGIN_FAILED` (`INVALID_TWO_FACTOR_CODE`).
3. **Given** một mã vừa dùng, **When** dùng lại trong cùng 30 giây, **Then** bị từ chối.
4. **Given** mã dự phòng, **When** dùng lần đầu, **Then** vào được; lần hai bị từ chối.
5. **Given** quá 5 phút sau bước mật khẩu, **Then** phải nhập lại mật khẩu.

### User Story 3 - Tắt / admin gỡ (Priority: P2)

Người dùng tắt 2FA bằng mã hiện tại hoặc mã dự phòng. Người mất điện thoại nhờ admin "Gỡ xác thực 2 lớp" → lần sau chỉ cần mật khẩu.

### User Story 4 - Công ty bắt buộc (Priority: P2)

Cấu hình máy chủ `APP_TWO_FACTOR_ENFORCEMENT=ADMINS|ALL`: người thuộc diện chưa bật chỉ thấy màn thiết lập; mọi API khác trả
`403 TWO_FACTOR_SETUP_REQUIRED` tới khi bật xong.

### Edge Cases

- Gõ mã có khoảng trắng, gạch ngang, chữ thường → vẫn nhận.
- Đồng hồ điện thoại lệch ±30 giây → vẫn nhận; lệch hơn → từ chối.
- Tài khoản LDAP cũng bật được 2FA (2FA độc lập với nguồn mật khẩu).
- Tài khoản bị khoá → bước 2 cũng bị chặn `ACCOUNT_DEACTIVATED`.

## Requirements *(mandatory)*

- **FR-001**: Mã TOTP RFC 6238 (SHA1, 6 số, 30 giây), chấp nhận lệch ±1 bước.
- **FR-002**: Secret lưu mã hoá AES-256-GCM; khoá riêng `APP_TWO_FACTOR_ENCRYPTION_KEY` (trống → suy từ JWT secret).
- **FR-003**: 10 mã dự phòng dùng một lần, chỉ lưu SHA-256, chỉ hiện lúc bật.
- **FR-004**: Đúng mật khẩu với tài khoản bật 2FA chỉ trả `challengeToken` (5 phút), KHÔNG trả access token; challenge token ký bằng khoá khác nên không dùng được như access token.
- **FR-005**: Mã TOTP đã dùng không dùng lại được (lưu bước đã dùng, khoá dòng khi kiểm).
- **FR-006**: Tắt 2FA cần mã hợp lệ; admin gỡ được cho người khác; mọi thao tác ghi nhật ký kiểm toán.
- **FR-007**: Chính sách bắt buộc NONE / ADMINS / ALL; bị buộc mà chưa bật thì chỉ được dùng API đăng nhập, `/api/me`, `/api/me/two-factor/**`.
- **FR-008**: Endpoint bước 2 bị giới hạn tần suất như đăng nhập (5 lần/phút/IP).

## Success Criteria *(mandatory)*

- **SC-001**: Biết mật khẩu nhưng không có điện thoại/mã dự phòng → không vào được (100% test).
- **SC-002**: Bật 2FA trong ≤ 1 phút với app Authenticator phổ biến.
- **SC-003**: Bản sao DB không chứa secret dạng rõ.

## Assumptions

- Không có SMS/email OTP, không "ghi nhớ thiết bị này" ở v1.
- Không có tạo lại mã dự phòng riêng — muốn mã mới thì tắt rồi bật lại.
- Khi bị buộc thiết lập, các dịch vụ chạy nền của app (realtime, danh sách hội thoại) có thể nhận 403 cho tới khi bật xong.
