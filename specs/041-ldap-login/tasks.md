# Tasks: Đăng nhập bằng LDAP / Active Directory

**Input**: Design documents from `specs/041-ldap-login/`
**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/auth-ldap.md

**Tests**: Có — spec yêu cầu integration test backend và test frontend (nguyên tắc VI).

## Phase 1: Setup

- [X] T001 Thêm dependency `com.unboundid:unboundid-ldapsdk` (version theo Spring Boot BOM) vào `chat-backend/pom.xml`
- [X] T002 [P] Thêm khối `app.auth.ldap.*` đọc từ env (mặc định `enabled: false`) vào `chat-backend/src/main/resources/application.yml` và các biến `APP_AUTH_LDAP_*` vào `.env.example`, `.env.prod.example`

## Phase 2: Foundational

- [X] T003 Tạo migration `chat-backend/src/main/resources/db/migration/V83__user_auth_source.sql` thêm cột `auth_source VARCHAR(16) NOT NULL DEFAULT 'LOCAL'` + CHECK
- [X] T004 Tạo enum `AuthSource` (`LOCAL`, `LDAP`) trong `chat-backend/src/main/java/com/example/chat/user/AuthSource.java`
- [X] T005 Thêm `authSource` vào `UserEntity` (cột `auth_source`, `@Enumerated(STRING)`), record `User` (thành phần cuối + constructor 15 tham số cũ mặc định `LOCAL`), `UserDto` (trường `authSource`) trong `chat-backend/src/main/java/com/example/chat/user/`
- [X] T006 Thêm `ApiException.serviceUnavailable(code, message)` (503) trong `chat-backend/src/main/java/com/example/chat/common/ApiException.java`
- [X] T007 [P] Tạo `LdapProperties` (`@ConfigurationProperties("app.auth.ldap")`, record có giá trị mặc định) trong `chat-backend/src/main/java/com/example/chat/auth/ldap/LdapProperties.java`
- [X] T008 [P] Tạo hằng mã lỗi `LdapErrorCodes` (`LDAP_ACCESS_DENIED`, `LDAP_UNAVAILABLE`, `PASSWORD_MANAGED_BY_LDAP`) trong `chat-backend/src/main/java/com/example/chat/auth/ldap/LdapErrorCodes.java`

## Phase 3: User Story 1 — Nhân viên đăng nhập bằng tài khoản công ty (P1) 🎯 MVP

**Goal**: tên + mật khẩu domain vào được app; lần đầu tạo tài khoản từ danh bạ.
**Independent Test**: `LdapLoginIT` nhóm "Đăng nhập LDAP" xanh.

- [X] T009 [P] [US1] Tạo `LdapIdentity` record và sealed `LdapAuthResult` (`Authenticated`, `InvalidCredentials`, `NotInAllowedGroup`, `Unavailable`) trong `chat-backend/src/main/java/com/example/chat/auth/ldap/`
- [X] T010 [US1] Tạo `LdapAuthenticator` (search-then-bind bằng UnboundID, escape filter, chặn mật khẩu rỗng, đúng 1 kết quả, kiểm `allowed-group-dn`, timeout, StartTLS, phân loại lỗi, không log mật khẩu) trong `chat-backend/src/main/java/com/example/chat/auth/ldap/LdapAuthenticator.java`
- [X] T011 [US1] Thêm `UserRepository.saveLdapUser(username, displayName, department, jobTitle, workEmail)` tạo user nguồn `LDAP` với hash `!LDAP`, xử lý trùng tên như `save` trong `chat-backend/src/main/java/com/example/chat/user/UserRepository.java` (+ constructor phù hợp ở `UserEntity`)
- [X] T012 [US1] Tạo `LdapLoginService.authenticate(username, password)` → `User` (gọi authenticator, map kết quả sang 401 / 403 `LDAP_ACCESS_DENIED` / 503 `LDAP_UNAVAILABLE`, tìm hoặc tạo user qua `LicenseSeatGuard`, xử lý race đăng nhập đầu) trong `chat-backend/src/main/java/com/example/chat/auth/ldap/LdapLoginService.java`
- [X] T013 [US1] Rẽ nhánh trong `AuthService.login`: user `LOCAL` hoặc LDAP tắt → luồng BCrypt cũ; còn lại → `LdapLoginService`; giữ `requireActiveAccount` cho cả hai trong `chat-backend/src/main/java/com/example/chat/auth/AuthService.java`
- [X] T014 [P] [US1] Unit test `LdapAuthenticatorTest` với `InMemoryDirectoryServer` (đúng/sai mật khẩu, không tồn tại, rỗng, injection `*`, 2 kết quả, ngoài nhóm, server tắt, sai mật khẩu tài khoản dịch vụ) trong `chat-backend/src/test/java/com/example/chat/auth/ldap/LdapAuthenticatorTest.java`
- [X] T015 [US1] Integration test `LdapLoginIT` (MockMvc + InMemoryDirectoryServer + `@DynamicPropertySource`): lần đầu tạo user + hồ sơ, lần hai dùng lại, khác hoa thường, sai mật khẩu = không tồn tại (cùng body), ngoài nhóm 403, LDAP down 503, user bị khoá 403 trong `chat-backend/src/test/java/com/example/chat/auth/ldap/LdapLoginIT.java`

## Phase 4: User Story 2 — Tài khoản nội bộ song song (P1)

**Goal**: admin LOCAL luôn vào được; không bị chiếm bởi người trùng tên trong danh bạ.
**Independent Test**: nhóm "Tài khoản nội bộ" trong `LdapLoginIT` xanh; `AuthControllerIT` hiện có vẫn xanh.

- [X] T016 [US2] Thêm test vào `LdapLoginIT`: admin LOCAL đăng nhập bằng mật khẩu nội bộ khi LDAP bật; LDAP down admin vẫn vào; trùng tên `admin` trong danh bạ với mật khẩu domain → 401 trong `chat-backend/src/test/java/com/example/chat/auth/ldap/LdapLoginIT.java`

## Phase 5: User Story 3 — Mật khẩu do công ty quản lý (P2)

**Goal**: chặn đổi/đặt lại mật khẩu cho tài khoản LDAP; app ẩn thao tác và hiện nhãn.
**Independent Test**: test đổi/reset mật khẩu trong `LdapLoginIT`; test frontend model + lỗi xanh.

- [X] T017 [US3] Chặn `changePassword` cho user `LDAP` (400 `PASSWORD_MANAGED_BY_LDAP`, kiểm trước khi so mật khẩu cũ) trong `chat-backend/src/main/java/com/example/chat/auth/AuthService.java`
- [X] T018 [US3] Chặn `resetPassword` và `reactivateUser` có mật khẩu mới cho user `LDAP` trong `chat-backend/src/main/java/com/example/chat/user/UserAdminService.java`
- [X] T019 [US3] Thêm test đổi mật khẩu / admin reset cho user LDAP → 400 vào `chat-backend/src/test/java/com/example/chat/auth/ldap/LdapLoginIT.java`
- [X] T020 [P] [US3] Thêm `AuthSource` + `authSource`/`isLdap` vào `AppUser` (fromJson/toJson/copyWith) trong `chat_frontend/lib/data/models/user.dart`
- [X] T021 [P] [US3] Thêm chuỗi `errLdapUnavailable`, `errLdapAccessDenied`, `errPasswordManagedByLdap`, `authSourceLdapBadge` vào `chat_frontend/lib/l10n/app_vi.arb`, `app_en.arb` và chạy `flutter gen-l10n`
- [X] T022 [US3] Map 3 mã lỗi mới theo `error.code` trước khi xét status trong `chat_frontend/lib/core/errors/user_facing_error.dart`
- [X] T023 [US3] Ẩn mục Đổi mật khẩu khi người dùng hiện tại là LDAP trong `chat_frontend/lib/features/chat/widgets/nav_rail.dart` và `chat_frontend/lib/features/chat/conversations_screen.dart`
- [X] T024 [US3] Hiện nhãn "LDAP" và ẩn Đặt lại mật khẩu cho user LDAP trong `chat_frontend/lib/features/admin/admin_user_management_pane.dart`
- [X] T025 [P] [US3] Test frontend: `AppUser.fromJson` đọc `authSource` (thiếu → LOCAL) và `friendlyErrorMessage` cho 3 mã mới trong `chat_frontend/test/data/models/app_user_auth_source_test.dart`, `chat_frontend/test/core/errors/ldap_error_messages_test.dart`

## Phase 6: Polish & Cross-Cutting

- [X] T026 [P] Cập nhật `docs-app-chat/api.md` (login, change-password, UserDto, mã lỗi mới)
- [X] T027 [P] Viết hướng dẫn cấu hình `docs-app-chat/ldap-login.md` (AD, OpenLDAP, truststore LDAPS, xử lý sự cố) và thêm vào bảng tài liệu `CLAUDE.md`
- [X] T028 Chạy `./mvnw test` cho các test auth/user/ldap và `flutter test` cho các test liên quan; `dart format` file Dart đã sửa

## Dependencies

- Phase 1 → Phase 2 → US1 → (US2, US3 song song). US2 chỉ thêm test trên luồng của US1.
- T010 cần T007, T009; T012 cần T010, T011, T006, T008; T013 cần T012.
- Frontend (T020–T025) độc lập với backend ngoài hợp đồng JSON.

## Parallel Example

```text
T007 LdapProperties   |  T008 LdapErrorCodes  |  T009 LdapIdentity/LdapAuthResult
T020 AppUser model    |  T021 l10n            |  T026 api.md  |  T027 ldap-login.md
```

## Implementation Strategy

MVP = Phase 1–3 (US1): nhân viên đăng nhập được bằng danh bạ. US2 chủ yếu là kiểm chứng (luồng LOCAL giữ nguyên ở T013). US3 hoàn thiện trải nghiệm và chặn thao tác mật khẩu.
