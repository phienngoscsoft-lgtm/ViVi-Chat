# Implementation Plan: Xác thực 2 lớp (TOTP)

**Branch**: `043-two-factor-auth` | **Spec**: [spec.md](spec.md)

## Summary

Package `auth/twofactor/`: TOTP tự viết theo RFC 6238 (+ Base32 RFC 4648, không thêm thư viện), secret mã hoá AES-GCM,
bảng `user_two_factor` + `user_recovery_codes` (V85). Đăng nhập trả `TwoFactorChallengeResponse` (sealed `LoginResponse`)
khi tài khoản bật 2FA; bước 2 ở `POST /api/auth/login/two-factor`. Chính sách bắt buộc đi theo claim `tfs` + `TwoFactorEnrollmentFilter`
(@Order 26), mô phỏng cơ chế `mcp` / `PasswordChangeEnforcementFilter` sẵn có. Tách `AdminAccessGuard` (kiểm admin lặp ở 3 nơi).

## Constitution Check

- Module tự chứa `auth/twofactor/`, xoá được gọn (bảng riêng, không thêm cột vào users). ✅
- Bảo mật: secret mã hoá, mã dự phòng băm, so sánh thời gian hằng, chống dùng lại, challenge token khoá riêng, rate limit. ✅
- Không over-engineer: không SMS, không "nhớ thiết bị". ✅
- Test: `TotpCodesTest` (vector RFC 6238/4648), `TwoFactorIT`, `TwoFactorEnforcementIT`. ✅

## Contract

| Endpoint | Ghi chú |
|---|---|
| `POST /api/auth/login` | 200 `AuthResponse` như cũ, hoặc `{ "twoFactorRequired": true, "challengeToken": "...", "expiresIn": 300 }` |
| `POST /api/auth/login/two-factor` `{challengeToken, code}` | 200 `AuthResponse`; 401 `INVALID_TWO_FACTOR_CODE` / `TWO_FACTOR_CHALLENGE_EXPIRED` |
| `GET /api/me/two-factor` | `{ enabled, recoveryCodesRemaining, setupRequired }` |
| `POST /api/me/two-factor/setup` | `{ secret, otpauthUri }` |
| `POST /api/me/two-factor/enable` `{code}` | `{ recoveryCodes: [...] }`; 400 `INVALID_TWO_FACTOR_CODE` / `TWO_FACTOR_SETUP_NOT_STARTED` |
| `POST /api/me/two-factor/disable` `{code}` | 204; 400 `INVALID_TWO_FACTOR_CODE` / `TWO_FACTOR_NOT_ENABLED` |
| `DELETE /api/users/{id}/two-factor` | admin, 204 |
| mọi API khác khi bị buộc | 403 `TWO_FACTOR_SETUP_REQUIRED` |

Cấu hình: `APP_TWO_FACTOR_ENFORCEMENT` (NONE), `APP_TWO_FACTOR_ISSUER` (ViVi Chat), `APP_TWO_FACTOR_ENCRYPTION_KEY`,
`APP_TWO_FACTOR_CHALLENGE_TTL` (5m).

## Frontend

`data/two_factor_repository.dart`, `AuthRepository.login` ném `TwoFactorRequiredException` → `TwoFactorLoginScreen`;
`TwoFactorSettingsDialog` + `TwoFactorSetupFlow` (QR bằng `qr_flutter` có sẵn); `TwoFactorSetupGate` bọc shell;
admin pane thêm "Gỡ xác thực 2 lớp".
