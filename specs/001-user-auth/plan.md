# Implementation Plan: User Authentication

**Branch**: `001-user-auth` | **Date**: 2026-05-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-user-auth/spec.md`

## Summary

Triển khai đăng ký / đăng nhập username + password cho app-chat, cấp JWT app token (HS256) để bảo vệ các endpoint nghiệp vụ, và hoàn tất luồng UX frontend (Login / Register / auto-redirect khi có/không có token hợp lệ).

**Bối cảnh quan trọng**: Tại thời điểm bắt đầu feature này, working tree đã có một bộ code **chưa commit** cài đặt phần lớn các thành phần auth (backend + frontend). Plan này **không re-implement** — nhiệm vụ là (1) audit code hiện có so với spec, (2) đóng các gap, (3) thêm test, (4) commit theo từng nhóm logic.

## Technical Context

**Language/Version**:
- Backend: Java 17 (Spring Boot 3.3.5)
- Frontend: Dart 3.x / Flutter 3.11+

**Primary Dependencies**:
- Backend: `spring-boot-starter-web`, `spring-boot-starter-validation`, `spring-boot-starter-data-jpa`, `spring-security-crypto` (chỉ dùng BCrypt — không enable full Spring Security), `io.jsonwebtoken:jjwt-api/impl/jackson 0.12.x`, `flyway-core`, `postgresql`
- Frontend: `flutter_riverpod`, `go_router`, `http` (qua `api_client.dart`), `flutter_secure_storage` (cho `auth_storage`)

**Storage**: PostgreSQL 16 (qua docker-compose dev), bảng `users` đã được tạo bởi `V1__init.sql`. ID dùng định dạng prefix-string `u_<12hex>` thay vì `UUID` thuần — sai khác có chủ đích so với spec, đã ghi nhận trong "Gap audit" và sẽ điều chỉnh spec/code cho khớp.

**Testing**:
- Backend: `spring-boot-starter-test` (JUnit 5 + MockMvc + Testcontainers cho Postgres trong integration).
- Frontend: `flutter_test` cho widget; HTTP mock cho repository.

**Target Platform**: Backend chạy JVM (localhost:8080 dev, container deploy production). Frontend Flutter — primary target Web + iOS, có thể chạy macOS.

**Project Type**: Mobile + API (backend Spring Boot + Flutter client + Centrifugo realtime).

**Performance Goals**: Login/register dưới 1s p95 trên LAN (SC-002). `/api/me` dưới 200ms p95.

**Constraints**:
- Backend memory < 512MB ở dev profile.
- Frontend startup → màn hình chính (với token hợp lệ) < 2s (SC-004).
- BCrypt cost = 10 (mặc định Spring) — đảm bảo register dưới 1s.

**Scale/Scope**: v1 phục vụ < 1000 user (cá nhân + bạn bè).

## Constitution Check

*GATE: Phải pass trước Phase 0. Re-check sau Phase 1.*

**Tình trạng constitution**: `.specify/memory/constitution.md` hiện còn ở dạng template chưa được customize cho dự án. Không có principle cụ thể để gate.

**Gate hành xử**: Áp dụng các nguyên tắc mặc định hợp lý cho dự án giai đoạn sớm:
- **Đơn giản trước**: Không enable full Spring Security framework chỉ vì cần JWT — đã đúng (project dùng `OncePerRequestFilter` đơn giản, BCrypt từ `spring-security-crypto`).
- **Test ở biên**: Bắt buộc có integration test cho luồng register/login/me (HTTP request → DB) và contract test cho 4 endpoint.
- **Tài liệu hiện diện**: Mọi endpoint công khai phải có entry trong `docs-app-chat/api.md`.
- **Không log secret**: Bắt buộc.

**Pass** — không có vi phạm cần justify trong Complexity Tracking.

## Project Structure

### Documentation (this feature)

```text
specs/001-user-auth/
├── plan.md              # File này
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output — OpenAPI cho 4 endpoint
│   └── auth-api.yaml
├── checklists/
│   └── requirements.md  # Đã có từ /speckit-specify
└── tasks.md             # Phase 2 output (/speckit-tasks)
```

### Source Code (repository root)

```text
chat-backend/
├── src/main/java/com/example/chat/
│   ├── auth/                          # ★ feature này
│   │   ├── AuthController.java        # Đã có — 3 endpoint /api/auth/{register,login}, /api/me
│   │   ├── AuthService.java           # Đã có — register/login logic
│   │   ├── AuthDtos.java              # Đã có — Request/Response records (cần sửa validation)
│   │   ├── AuthFilter.java            # Đã có — parse Bearer → req attribute
│   │   ├── AppJwtService.java         # Đã có — issue/parse HS256
│   │   ├── PasswordHasher.java        # Đã có — wrap BCryptPasswordEncoder
│   │   └── SecurityConfig.java        # ❗ THIẾU — cần thêm để chặn /api/** trừ /api/auth/** khi không có token
│   ├── user/                          # ★ entity/repo
│   │   ├── User.java                  # Đã có — domain record
│   │   ├── UserEntity.java            # Đã có — JPA entity
│   │   ├── UserDto.java               # Đã có — REST DTO
│   │   ├── UserRepository.java        # Đã có — facade
│   │   └── UserJpaRepository.java     # Đã có — Spring Data
│   ├── common/                        # Đã có — ApiException, ApiError, GlobalExceptionHandler
│   └── config/AppProperties.java      # Đã có — app.jwt.secret, ttl-minutes
└── src/main/resources/db/migration/
    └── V1__init.sql                   # Đã có — bảng users

chat-backend/src/test/java/com/example/chat/auth/   # ❗ THIẾU
├── AuthControllerIT.java              # Integration test (Testcontainers Postgres)
├── AuthServiceTest.java               # Unit test
├── AppJwtServiceTest.java             # Unit test
└── AuthFilterTest.java                # Unit test

chat_frontend/lib/
├── core/
│   ├── router.dart                    # Đã có — kiểm tra có route guard không
│   ├── env.dart                       # Đã có
│   └── theme.dart                     # Đã có
├── data/
│   ├── api_client.dart                # Đã có — đảm bảo gắn Authorization header
│   ├── auth_repository.dart           # Đã có — register/login/logout
│   └── models/user.dart               # Đã có
├── services/
│   └── auth_storage.dart              # Đã có — flutter_secure_storage
├── features/auth/
│   ├── login_screen.dart              # Đã có
│   └── register_screen.dart           # Đã có
└── app.dart, main.dart                # Đã có

chat_frontend/test/                    # ❗ THIẾU widget test cho login/register
```

**Structure Decision**: Single-repo monorepo style — `chat-backend/` (Spring Boot) và `chat_frontend/` (Flutter) là 2 dự án con. Code auth được tách thành module `auth/` (logic xác thực) và `user/` (entity + persistence) trong backend; frontend tách `data/` (repository) khỏi `features/auth/` (UI).

## Gap audit (Hiện trạng code vs Spec)

Đánh giá nhanh dựa trên file đã đọc. Chi tiết phương án xử lý nằm trong `research.md` (Phase 0).

| # | Khu vực | Hiện trạng | Spec yêu cầu | Hành động |
|---|---------|------------|--------------|-----------|
| G1 | `AuthDtos.RegisterRequest` validation | `password @Size(min=6, max=128)` | password min 8 (FR-004) | Sửa `min=8` |
| G2 | `AuthDtos.RegisterRequest` validation | `username @Size(min=3, max=64)`, không có pattern | 3-32 ký tự, `[a-zA-Z0-9_]+` (FR-003) | Thêm `@Pattern("^[a-zA-Z0-9_]+$")` + `max=32` |
| G3 | `AuthFilter` | Permissive — không có token vẫn cho qua, để controller tự ApiException | FR-010 + FR-011: chặn `/api/**` thiếu/sai token, trừ `/api/auth/**` | Thêm `SecurityConfig` (servlet filter) hoặc nâng cấp `AuthFilter` để reject 401 ngay tại filter cho path không bắt đầu bằng `/api/auth/` (whitelist + actuator/health) |
| G4 | DB ID format | `u_<12hex>` varchar(40) | Spec viết "id UUID" trong Input | Spec đã linh hoạt ở Requirements (chỉ nói "định danh duy nhất"). Cập nhật **Assumptions** spec để khớp với hiện trạng, KHÔNG đổi DB schema |
| G5 | Test backend | 0 file test | SC-003 / SC-005 / SC-006 cần verify | Thêm 4 file test (xem cây thư mục) |
| G6 | Frontend route guard | Chưa kiểm tra | FR-016, FR-017 | Audit `core/router.dart`, fix nếu cần |
| G7 | Frontend widget test | Chưa có | Quy ước nội bộ | Thêm widget test cho `LoginScreen`, `RegisterScreen` |
| G8 | Centrifugo token endpoint | `CentrifugoTokenController` đã tồn tại nhưng có thể dùng path cũ `/api/test/token` | Spec **không** sửa endpoint này trong feature 001 | Defer — feature sau xử lý |
| G9 | Error JSON envelope | `common/ApiError` + `GlobalExceptionHandler` có sẵn | Cần status 409/401/400 đúng và message rõ | Verify trong contract test |

## Complexity Tracking

> Không có violation cần justify. Cột này để trống.
