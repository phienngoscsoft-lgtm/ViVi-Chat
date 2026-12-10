# app-chat — Project instructions

Hướng dẫn cho Claude Code khi làm việc trong repo này. **Luôn trả lời người dùng bằng tiếng Việt.**

## Tổng quan

Ứng dụng chat cá nhân, kiến trúc realtime 3 thành phần:

```
chat_frontend (Flutter)  ⇄  chat-backend (Spring Boot :8080)  ⇄  centrifugo (:8000)
```

Chi tiết kiến trúc: [docs-app-chat/architecture.md](docs-app-chat/architecture.md).

## Nguyên tắc cốt lõi (BẮT BUỘC)

Đây là kim chỉ nam cho mọi thay đổi code trong repo. Khi có xung đột giữa "nhanh" và "rõ ràng / dễ bảo trì" → ưu tiên rõ ràng.

### 1. Code dễ đọc, rõ ràng rành mạch
- **Đặt tên nói lên ý đồ**: `findActiveUserByUsername` thay vì `getUser`. Tên class/method/biến phải đọc xong là hiểu — không cần đọc thân hàm để đoán.
- **Một hàm làm một việc**. Nếu phải dùng "và" để mô tả → tách. Mục tiêu: thân hàm ≤ ~30 dòng, tham số ≤ 4. Lồng nhau ≤ 2 cấp; vượt thì early-return hoặc tách hàm.
- **Tránh viết tắt vô nghĩa** (`u`, `usr`, `mgr`). Trừ scope rất nhỏ (vòng lặp ngắn) hoặc thuật ngữ chuẩn (`id`, `dto`, `req`).
- **Comment giải thích "vì sao", không giải thích "cái gì"**. Code đã nói "cái gì". Comment chỉ thêm khi có ràng buộc ngầm, workaround, hoặc invariant không rõ từ tên.
- **Không magic number / magic string**. Đẩy lên constant có tên hoặc enum.
- **Format & lint là bắt buộc**: backend follow style hiện có; frontend chạy `dart format .` trước khi commit.

### 2. Phân chia module hợp lý — separation of concerns
- **Backend — package theo nghiệp vụ (feature), không theo layer kỹ thuật**. Mỗi feature là một package dưới `com.example.chat`: `auth/`, `user/`, `chat/dm/`, `chat/room/`, `centrifugo/`. Trong package tự chứa controller / service / repository / dto của riêng nó. **Không** gom toàn bộ controller vào `controllers/`, service vào `services/`.
- **Tách rõ 4 vai trò trong mỗi feature**:
  - `Controller` — chỉ nhận HTTP, validate input shape, gọi service, trả DTO. **Không** chứa business logic, không gọi repository trực tiếp.
  - `Service` — business logic, orchestration. Không biết HTTP. Không tham chiếu `HttpServletRequest`, không trả `ResponseEntity`.
  - `Repository` — chỉ truy cập dữ liệu. Không chứa logic nghiệp vụ.
  - `Dto / Entity / Domain` — **tách 3 lớp**: `*Entity` (JPA) ≠ `*Dto` (REST) ≠ domain record. Không lộ entity ra controller.
- **Frontend — tách `data` / `services` / `features`** như đã định trong [docs-app-chat/dev-guide.md](docs-app-chat/dev-guide.md):
  - `core/` — hạ tầng chung (router, theme, env, result).
  - `data/` — repository + model + api_client. Không import widget.
  - `services/` — wrapper cho IO (storage, centrifugo). Không import widget.
  - `features/<feature>/` — UI screen + state cho feature đó. Mỗi feature gói trọn trong thư mục riêng.
  - Widget **không** gọi `http` trực tiếp — luôn qua repository.
- **Hướng phụ thuộc một chiều**: `features → data/services → core`. Không bao giờ ngược lại. Không có vòng phụ thuộc giữa các feature.
- **Không tạo file `utils.dart` / `Helpers.java` chung chung**. Util phải thuộc về một domain rõ ràng; nếu không tìm được chỗ hợp lý → thường là chưa cần.

### 3. Dễ mở rộng, dễ bảo trì
- **Boundary ở interface, không ở implementation**. Service phụ thuộc `UserRepository` (interface/facade), không phụ thuộc `UserJpaRepository` trực tiếp. Khi thay storage chỉ cần thêm impl mới.
- **Open/Closed một cách thực dụng**: khi thêm tính năng tương tự (vd loại tin nhắn mới, provider auth mới) → mở rộng bằng class/strategy mới, không sửa code cũ đang chạy đúng.
- **Cấu hình qua `application.yml` + `@ConfigurationProperties`** (xem `config/AppProperties.java`). Không hard-code URL, secret, TTL, limit trong code.
- **Idempotent ở chỗ cần** (publish message, tạo user, init resource). Dễ retry, dễ test.
- **Phụ thuộc rõ ràng qua constructor** (`@RequiredArgsConstructor`). Không dùng field injection, không dùng service locator, không singleton tự xoay.
- **Có test ở biên**: mọi endpoint công khai cần ít nhất 1 integration test (happy path + 1 error path). Test là tài liệu sống cho hành vi mong đợi.

### 4. Đừng over-engineer — nhưng đừng bừa bãi
- Không thêm abstraction (interface, factory, generic) khi chưa có nhu cầu thứ hai. Ba dòng giống nhau tốt hơn một abstraction sai.
- Không thêm tham số / flag "phòng khi cần". Khi cần → mới thêm.
- Không gom hàm "tiện ích" khắp nơi. Mỗi tiện ích phải có chủ.
- Cùng lúc: **không nhân bản logic**. Nếu cùng một quy tắc lặp ở 3 chỗ → đó là tín hiệu cần tách.

### 5. Khi không chắc — chọn cách dễ xoá
Code dễ xoá > code dễ tái sử dụng. Nếu một thay đổi có thể đóng gói thành module độc lập có thể xoá mà không gãy chỗ khác → đi hướng đó.

## Cấu trúc thư mục

```
app-chat/
├── chat-backend/        Spring Boot 3.3.5 (Java 17, Maven)
├── chat_frontend/       Flutter 3.11+ (Dart 3.x)
├── centrifugo/          Centrifugo server (Go) — source + config dev
├── docs-app-chat/       Tài liệu phát triển (architecture, api, dev-guide, setup, roadmap, data-model)
├── specs/               Spec Kit features
├── .specify/            Spec Kit infra (templates, scripts, memory)
├── docker-compose.dev.yml   Centrifugo + Redis + Postgres + MinIO
├── Makefile             Shortcut lệnh dev
├── .env.example         Mẫu biến môi trường
└── README.md
```

## Stack & version

| Thành phần | Phiên bản |
|-----------|-----------|
| Java | 17 |
| Spring Boot | 3.3.5 |
| Dart / Flutter | 3.x / 3.11+ |
| PostgreSQL | 15 (compose) / 16 (target) |
| Centrifugo | v6 |
| Redis | 7-alpine |
| MinIO | latest (giai đoạn 2 — attachments) |

Phụ thuộc chính:
- Backend: `spring-boot-starter-{web,validation,data-jpa}`, `spring-security-crypto` (BCrypt only — KHÔNG bật full Spring Security), `io.jsonwebtoken:jjwt-* 0.12.x`, `flyway-core`, `postgresql`.
- Frontend: `flutter_riverpod`, `go_router`, `http`, `flutter_secure_storage`, `centrifuge`.

## Lệnh thường dùng

Ưu tiên dùng `make`:

```bash
make up              # docker compose: centrifugo + redis (+ postgres/minio nếu enable)
make down
make logs            # tail centrifugo
make backend         # mvn spring-boot:run (port 8080)
make backend-test    # mvn test
make backend-build   # mvn -DskipTests package
make frontend        # flutter run -d chrome
make frontend-test   # flutter test
make frontend-build  # flutter build web
make clean
```

Lệnh trực tiếp khi cần kiểm soát:
```bash
cd chat-backend && ./mvnw spring-boot:run
cd chat_frontend && flutter pub get && flutter run -d chrome
```

Setup local đầy đủ (env, troubleshooting): [docs-app-chat/setup.md](docs-app-chat/setup.md).

## Quy ước code

### Backend (Spring Boot)
- DTO là `record`. Không trả `ResponseEntity` trừ khi cần custom status/header.
- Validation: `@Valid` + Jakarta (`@NotBlank`, `@Size`, `@Pattern`).
- Exception map qua `@RestControllerAdvice` → `common/ApiError` JSON envelope (xem [docs-app-chat/api.md](docs-app-chat/api.md) phần "Quy ước lỗi").
- Logger: `org.slf4j.Logger` (hoặc Lombok `@Slf4j`). **Không** dùng `System.out`.
- Lombok: `@Slf4j`, `@RequiredArgsConstructor`. Không lạm dụng `@Data` cho entity.
- Cấu trúc package dưới `com.example.chat`: `auth/`, `user/`, `chat/{dm,room}/`, `centrifugo/`, `common/`, `config/`, `health/`.

#### Test backend — mô tả rõ để dễ review (BẮT BUỘC)

Stack: JUnit 5 + MockMvc + AssertJ; integration test dùng Testcontainers Postgres.

**Mọi test trong `chat-backend` phải có mô tả rõ ràng** để khi review chỉ cần đọc tên test + `@DisplayName` là biết test đang verify hành vi gì, input nào, expected ra sao — không cần đọc thân test.

Quy ước cụ thể:

1. **`@DisplayName` bằng tiếng Việt, mô tả hành vi nghiệp vụ** — không phải mô tả kỹ thuật.
   - Tốt: `@DisplayName("Đăng ký với username đã tồn tại → trả 409 CONFLICT")`
   - Tệ: `@DisplayName("testRegisterFail")`

2. **Tên method theo pattern `should<Behavior>_when<Condition>`** hoặc `<action>_<condition>_<expected>`.
   - `shouldReturn401_whenTokenExpired`
   - `register_duplicateUsername_returns409`

3. **Cấu trúc thân test theo AAA (Arrange / Act / Assert)** — đánh comment `// given`, `// when`, `// then` khi test dài > ~10 dòng. Test ngắn có thể bỏ.

4. **Tổ chức bằng `@Nested` theo nhóm hành vi** — mỗi `@Nested` đại diện một nhánh (happy path / validation / auth / error). Khi mở report chỉ cần đọc cây là hiểu bao phủ.
   ```
   AuthControllerIT
   ├── Đăng ký
   │   ├── Thành công với input hợp lệ → 200 + JWT
   │   ├── Username đã tồn tại (case-insensitive) → 409
   │   ├── Password < 8 ký tự → 400 VALIDATION_FAILED
   │   └── Username sai pattern → 400 VALIDATION_FAILED
   ├── Đăng nhập
   │   ├── Đúng thông tin → 200 + JWT
   │   ├── Sai password → 401 (cùng message với user không tồn tại)
   │   └── User không tồn tại → 401 (cùng message)
   └── GET /api/me
       ├── Token hợp lệ → 200 + thông tin user
       ├── Thiếu Authorization header → 401
       └── Token hết hạn → 401
   ```

5. **Mỗi test verify một hành vi** — không gộp nhiều assertion thuộc nhiều nhánh khác nhau vào một test. Nếu cần verify nhiều field của cùng một response → OK.

6. **Trace tới spec / requirement** khi liên quan tới Success Criteria hoặc Functional Requirement của feature: thêm comment 1 dòng đầu test `// FR-004: password tối thiểu 8 ký tự` để reviewer đối chiếu nhanh với [`specs/NNN-*/spec.md`](specs/).

7. **Đặt tên biến test theo vai trò nghiệp vụ**, không phải `data1`, `req2`: `validRegisterRequest`, `expiredToken`, `existingUser`.

8. **Assertion message khi cần**: với assertion dễ gây nhầm (vd so sánh field trong list) thêm `as("…")` của AssertJ giải thích kỳ vọng.

9. **Tên file & vị trí**:
   - Unit: `<Class>Test.java` cạnh package nguồn (vd `auth/AuthServiceTest.java`).
   - Integration: hậu tố `IT` (vd `AuthControllerIT.java`), dùng `@SpringBootTest` + Testcontainers.

Ví dụ chuẩn:

```java
@Nested
@DisplayName("POST /api/auth/register")
class Register {

    @Test
    @DisplayName("Username đã tồn tại (case-insensitive) → 409 CONFLICT")
    void register_duplicateUsernameCaseInsensitive_returns409() throws Exception {
        // given — user "Alice" đã tồn tại
        userRepository.save(new UserEntity("Alice", "hash", "Alice", Instant.now()));
        var body = """
            { "username": "alice", "password": "secret123" }
            """;

        // when / then
        mockMvc.perform(post("/api/auth/register")
                .contentType(APPLICATION_JSON).content(body))
            .andExpect(status().isConflict())
            .andExpect(jsonPath("$.error").value("CONFLICT"));
    }
}
```

### Frontend (Flutter)
- State: **Riverpod** (`flutter_riverpod`), state class dùng `freezed` khi cần.
- Routing: `go_router` ([chat_frontend/lib/core/router.dart](chat_frontend/lib/core/router.dart)).
- HTTP: `package:http` qua `data/api_client.dart` (đã có auth interceptor đính `Authorization: Bearer`).
- Realtime: package `centrifuge`.
- Lưu JWT app: `flutter_secure_storage` qua `services/auth_storage.dart`.
- Format: `dart format .`. Lint: `flutter_lints`.
- Test: `flutter test`, mock bằng `mocktail`.
- **Thông báo (Toast/Notification)**: Sử dụng lớp phủ Toast tùy chỉnh ở giữa màn hình bằng `AppToast.show(context, message)` thay vì dùng `SnackBar` trượt lên từ dưới đáy màn hình.

Chi tiết quy ước & cấu trúc đầy đủ: [docs-app-chat/dev-guide.md](docs-app-chat/dev-guide.md).

## Quy ước Git

- Branch chính: `main` (deploy được).
- Nhánh feature: `feat/<scope>-<short>` (vd `feat/auth-login`).
- Nhánh fix: `fix/<scope>-<short>`.
- Branch Spec Kit: `NNN-<slug>` (vd `001-user-auth`).
- Commit theo Conventional Commits: `feat(auth): ...`, `fix(centrifugo): ...`, `chore: ...`, `docs(api): ...`.

## Biến môi trường

Nguồn chuẩn: [.env.example](.env.example). Copy thành `.env` rồi đổi secret. **KHÔNG commit `.env`.**

Nhóm chính: `CENTRIFUGO_*` (API_URL, API_KEY, HMAC_SECRET, ADMIN_*, TOKEN_TTL), `APP_JWT_SECRET` + `APP_JWT_TTL_MINUTES`, `POSTGRES_*` + `DATABASE_URL`, `REDIS_URL`, `MINIO_*`.

## Bảo mật — bắt buộc

- KHÔNG commit secret (`.env`, `application-*.yml` chứa secret thật, key files).
- KHÔNG log password, token, HMAC secret, dữ liệu PII.
- `APP_JWT_SECRET` và `CENTRIFUGO_HMAC_SECRET` đọc từ env; mặc định trong code chỉ là placeholder dev.
- Login phải trả CÙNG message cho "user không tồn tại" và "sai password" (chống user enumeration).
- BCrypt cost = 10 (mặc định Spring).

## API & contract

- Danh sách endpoint + quy ước lỗi: [docs-app-chat/api.md](docs-app-chat/api.md).
- OpenAPI auth: [specs/001-user-auth/contracts/auth-api.yaml](specs/001-user-auth/contracts/auth-api.yaml).
- Tích hợp Centrifugo (kênh, JWT, namespace): [docs-app-chat/centrifugo-integration.md](docs-app-chat/centrifugo-integration.md).

## Definition of Done

- [ ] Có test (unit; integration nếu chạm boundary HTTP/DB).
- [ ] `mvn verify` xanh (backend), `flutter test` xanh (frontend) nếu liên quan.
- [ ] Cập nhật tài liệu chạm tới (`docs-app-chat/api.md`, `roadmap.md`, spec artifact…).
- [ ] Test thủ công end-to-end nếu thay đổi UI / luồng realtime.
- [ ] Không secret / log nhạy cảm bị commit.

## Spec-Driven Development

Repo dùng [Spec Kit](.specify/). Quy trình một feature mới qua skill `speckit-flow`:

```
specify → (clarify) → plan → tasks → (analyze) → implement
```

Mỗi feature sống trong `specs/NNN-<slug>/` với artifact: `spec.md`, `plan.md`, `research.md`, `data-model.md`, `quickstart.md`, `contracts/`, `tasks.md`, `checklists/`.

## Tài liệu tham khảo

| File | Nội dung |
|------|----------|
| [docs-app-chat/architecture.md](docs-app-chat/architecture.md) | Sơ đồ thành phần, ADR ngắn |
| [docs-app-chat/setup.md](docs-app-chat/setup.md) | Cài đặt local, troubleshooting |
| [docs-app-chat/build-guide.md](docs-app-chat/build-guide.md) | Build từng nền tảng: backend, web, Android, iOS, macOS, Windows, bộ cài on-premise |
| [docs-app-chat/api.md](docs-app-chat/api.md) | Endpoint backend + quy ước lỗi |
| [docs-app-chat/dev-guide.md](docs-app-chat/dev-guide.md) | Quy ước code chi tiết, env vars |
| [docs-app-chat/centrifugo-integration.md](docs-app-chat/centrifugo-integration.md) | JWT, kênh, namespace Centrifugo |
| [docs-app-chat/data-model.md](docs-app-chat/data-model.md) | Schema giai đoạn 2+ |
| [docs-app-chat/roadmap.md](docs-app-chat/roadmap.md) | Lộ trình phát triển |
| [docs-app-chat/on-premise-license.md](docs-app-chat/on-premise-license.md) | Bản quyền on-premise: cấp license, đóng gói, gia hạn |
| [docs-app-chat/ldap-login.md](docs-app-chat/ldap-login.md) | Đăng nhập bằng LDAP / Active Directory: cấu hình AD, OpenLDAP, chứng chỉ, xử lý sự cố |
| [docs-app-chat/deploy-runbook-onprem.md](docs-app-chat/deploy-runbook-onprem.md) | Runbook từng bước: đóng gói → copy lên VPS → cài đặt → sự cố |
| [docs-app-chat/mobile-release-signing.md](docs-app-chat/mobile-release-signing.md) | Ký APK phát hành: tạo keystore, key.properties, sao lưu |
| [docs-app-chat/data-protection-ops.md](docs-app-chat/data-protection-ops.md) | Bảo vệ dữ liệu lưu trữ: khoá sao lưu, thay khoá, mã hoá kho tệp/ổ đĩa, vai trò vận hành, kiểm tra bảo vệ |

---

<!-- SPECKIT START -->
Active feature plan: [specs/048-at-rest-protection/plan.md](specs/048-at-rest-protection/plan.md)

For technologies, structure, and shell commands used in the current feature, read the plan above and its sibling artifacts (research.md, data-model.md, contracts/, quickstart.md).
<!-- SPECKIT END -->
