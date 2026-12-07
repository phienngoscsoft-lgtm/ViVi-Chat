# Implementation Plan: Đăng nhập bằng LDAP / Active Directory

**Branch**: `041-ldap-login` | **Date**: 2026-12-07 | **Spec**: [spec.md](spec.md)
**Input**: Feature specification from `specs/041-ldap-login/spec.md`

## Summary

Thêm xác thực qua danh bạ LDAP/AD vào `POST /api/auth/login` hiện có. Khi `app.auth.ldap.enabled=true`,
người dùng chưa có tài khoản hoặc có tài khoản nguồn `LDAP` được xác thực bằng danh bạ (tra bằng tài khoản
dịch vụ → bind bằng DN người dùng); lần đầu thành công thì tạo tài khoản chat (JIT). Tài khoản nguồn `LOCAL`
giữ nguyên luồng BCrypt. Thêm cột `users.auth_source`, chặn đổi/đặt lại mật khẩu cho tài khoản LDAP, trả
`authSource` cho app để ẩn các thao tác mật khẩu và hiện nhãn "LDAP" ở màn quản trị.

## Technical Context

**Language/Version**: Java 17 (Spring Boot 3.3.5); Dart 3.x / Flutter 3.11+
**Primary Dependencies**: thêm `com.unboundid:unboundid-ldapsdk` (version do Spring Boot BOM quản lý); không bật Spring Security
**Storage**: PostgreSQL — migration `V83__user_auth_source.sql`
**Testing**: JUnit 5 + MockMvc + AssertJ; `InMemoryDirectoryServer` của UnboundID làm máy chủ LDAP giả trong test; `flutter test`
**Target Platform**: máy chủ on-premise (Linux/Docker); app Flutter mọi nền tảng
**Project Type**: web service + app đa nền tảng
**Performance Goals**: một lượt đăng nhập LDAP = 1 kết nối, 2 bind + 1 search; cắt sau `connect-timeout`/`read-timeout` (mặc định 5s mỗi bước, tổng ≤ 10s — SC-004)
**Constraints**: không log mật khẩu (FR-018); chống LDAP injection (FR-004); không anonymous bind (FR-005)
**Scale/Scope**: doanh nghiệp vài trăm – vài nghìn người; không pool kết nối ở v1 (đăng nhập không phải đường nóng)

## Constitution Check

| Nguyên tắc | Đánh giá |
|---|---|
| I. Code dễ đọc | Tách `LdapAuthenticator` (nói chuyện với danh bạ) khỏi `LdapLoginService` (tìm/tạo user) và `AuthService` (rẽ nhánh nguồn). Kết quả xác thực là sealed interface, không dùng exception cho luồng thường. ✅ |
| II. Module theo nghiệp vụ | Package mới `auth/ldap/` tự chứa properties, authenticator, service. Controller không đổi. ✅ |
| III. Cấu hình qua `@ConfigurationProperties` | `LdapProperties` prefix `app.auth.ldap`, mọi giá trị đọc từ env. ✅ |
| IV. Không over-engineer | Không thêm interface cho authenticator (chỉ một impl; test dùng máy chủ LDAP thật trong bộ nhớ). Không pool kết nối, không đồng bộ hồ sơ. ✅ |
| V. Bảo mật | Escape filter, chặn mật khẩu rỗng, 401 đồng nhất, tài khoản LOCAL không tự liên kết, không log mật khẩu, không có tuỳ chọn bỏ kiểm chứng chỉ. ✅ |
| VI. Test ở biên | `LdapLoginIT` (MockMvc + InMemoryDirectoryServer + Postgres test) phủ happy path và các nhánh lỗi; `LdapAuthenticatorTest` phủ injection, nhiều kết quả, nhóm. ✅ |
| VII. Vietnamese-first | `@DisplayName` tiếng Việt, thông báo vi + en. ✅ |

Không có vi phạm cần biện minh.

## Project Structure

### Documentation (this feature)

```text
specs/041-ldap-login/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── auth-ldap.md
└── tasks.md
```

### Source Code (repository root)

```text
chat-backend/
├── pom.xml                                         # + unboundid-ldapsdk
├── src/main/java/com/example/chat/
│   ├── auth/
│   │   ├── AuthService.java                        # rẽ nhánh LOCAL / LDAP; chặn đổi mật khẩu LDAP
│   │   └── ldap/
│   │       ├── LdapProperties.java                 # @ConfigurationProperties("app.auth.ldap")
│   │       ├── LdapAuthenticator.java              # tra cứu + bind bằng UnboundID
│   │       ├── LdapAuthResult.java                 # sealed: Authenticated / InvalidCredentials / NotInAllowedGroup / Unavailable
│   │       ├── LdapIdentity.java                   # record thuộc tính lấy từ danh bạ
│   │       ├── LdapLoginService.java               # xác thực + tìm/tạo user JIT, ném ApiException theo mã
│   │       └── LdapErrorCodes.java                 # hằng mã lỗi
│   ├── common/ApiException.java                    # + serviceUnavailable(code, message)
│   └── user/
│       ├── AuthSource.java                         # enum LOCAL / LDAP
│       ├── User.java / UserEntity.java             # + authSource
│       ├── UserRepository.java                     # + saveLdapUser(...)
│       ├── UserDto.java                            # + authSource
│       └── UserAdminService.java                   # chặn reset/đặt mật khẩu cho LDAP
├── src/main/resources/
│   ├── application.yml                             # app.auth.ldap.*
│   └── db/migration/V83__user_auth_source.sql
└── src/test/java/com/example/chat/auth/ldap/
    ├── LdapAuthenticatorTest.java
    └── LdapLoginIT.java

chat_frontend/lib/
├── data/models/user.dart                           # + AuthSource, isLdap
├── core/errors/user_facing_error.dart              # map 3 mã lỗi mới
├── features/chat/widgets/nav_rail.dart             # ẩn Đổi mật khẩu (desktop)
├── features/chat/conversations_screen.dart         # ẩn Đổi mật khẩu (mobile)
├── features/admin/admin_user_management_pane.dart  # nhãn LDAP, ẩn Đặt lại mật khẩu
└── l10n/app_vi.arb, app_en.arb                     # chuỗi mới
```

**Structure Decision**: giữ cấu trúc feature-package hiện có; mọi thứ nói chuyện với LDAP nằm trong `auth/ldap/`
để xoá được gọn nếu bỏ tính năng.

## Complexity Tracking

Không có.
