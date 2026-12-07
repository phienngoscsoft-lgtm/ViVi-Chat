# Tasks: Xác thực 2 lớp

- [X] T001 Migration `V85__user_two_factor.sql` (bảng `user_two_factor`, `user_recovery_codes`)
- [X] T002 [P] `Base32`, `TotpCodes` (RFC 6238) + `TotpCodesTest` với vector chuẩn
- [X] T003 [P] `TwoFactorProperties`, `TwoFactorSecretCipher` (AES-GCM), cấu hình `application.yml` + `.env.example`
- [X] T004 Entity, JPA repository, `TwoFactorRepository`
- [X] T005 `TwoFactorService` (thiết lập, xác nhận, tắt, admin gỡ, kiểm mã đăng nhập, mã dự phòng, chống dùng lại)
- [X] T006 `TwoFactorChallengeTokens` (khoá ký riêng), `AuthDtos.LoginResponse`, `AuthService.completeTwoFactorLogin`, endpoint bước 2
- [X] T007 Claim `tfs` + `TwoFactorEnrollmentFilter` (chính sách bắt buộc)
- [X] T008 `TwoFactorController` + `AdminAccessGuard` (dùng chung với audit)
- [X] T009 Audit: `TWO_FACTOR_ENABLED/DISABLED/RESET/RECOVERY_CODE_USED`
- [X] T010 `TwoFactorIT`, `TwoFactorEnforcementIT`
- [X] T011 [P] Frontend: model + repository, đăng nhập 2 bước, `TwoFactorLoginScreen`
- [X] T012 Frontend: `TwoFactorSettingsDialog`, `TwoFactorSetupFlow`, `TwoFactorSetupGate`, menu desktop/mobile, admin gỡ
- [X] T013 [P] Frontend test `two_factor_test.dart`; vá lớp giả `AuthRepository`
- [X] T014 Tài liệu `docs-app-chat/api.md`
