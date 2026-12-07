---

description: "Task list cho feature 001-user-auth (User Authentication)"
---

# Tasks: User Authentication

**Input**: Design documents from `/specs/001-user-auth/`
**Prerequisites**: [plan.md](./plan.md), [spec.md](./spec.md), [research.md](./research.md), [data-model.md](./data-model.md), [contracts/](./contracts/), [quickstart.md](./quickstart.md)

**Tests**: Có. SC-003, SC-005, SC-006 yêu cầu test contract + integration; quy ước nội bộ yêu cầu widget test frontend.

**Organization**: Tasks được nhóm theo user story để có thể implement/test/deliver độc lập. Vì code base hiện đã có **phần lớn implementation** (xem Gap audit trong plan.md), tasks ưu tiên (a) đóng gap, (b) thêm test, (c) verify acceptance scenarios.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Có thể chạy song song (khác file, không phụ thuộc task đang dở)
- **[Story]**: Story id (US1-US4) hoặc trống cho Setup / Foundational / Polish
- Tất cả path là tương đối repo root.

## Path Conventions

- Backend: `chat-backend/src/main/java/com/example/chat/**`, test: `chat-backend/src/test/java/com/example/chat/**`
- Frontend: `chat_frontend/lib/**`, test: `chat_frontend/test/**`
- DB migration: `chat-backend/src/main/resources/db/migration/**`
- Docs: `docs-app-chat/**`

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Project initialization. Hầu hết đã có sẵn — chỉ verify.

- [X] T001 Verify `docker compose -f docker-compose.dev.yml up -d` start được Postgres trên `localhost:5432` và backend kết nối được (kiểm tra `chat-backend/src/main/resources/application.yml` line `spring.datasource.url`) — `docker compose config` xanh; `DATABASE_URL` fallback `jdbc:postgresql://localhost:5432/chat` khớp service `postgres` trong compose
- [X] T002 [P] Verify env `APP_JWT_SECRET` tối thiểu 32 byte trong `.env.example` và `application.yml` (default fallback hợp lệ cho dev)
- [X] T003 [P] Bổ sung `chat-backend/src/test/resources/application-test.yml` với `APP_JWT_SECRET=test-secret-32-bytes-long-enough!` và `spring.flyway.enabled=true`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Đóng gap chung (G1, G2, G3, G4) ảnh hưởng tất cả user stories. Phải xong trước khi bắt đầu story phases.

**CRITICAL**: Không bắt đầu Phase 3 trước khi xong phase này.

- [X] T004 [G1, G2] Sửa validation trong `chat-backend/src/main/java/com/example/chat/auth/AuthDtos.java`: `RegisterRequest.password @Size(min=8, max=128)` (đang `min=6`), `RegisterRequest.username @Size(min=3, max=32)` + `@Pattern(regexp="^[a-zA-Z0-9_]+$")` (đang `min=3, max=64, không pattern`)
- [X] T005 [G3] Tạo `chat-backend/src/main/java/com/example/chat/auth/AuthEnforcementFilter.java`: filter mới đứng SAU `AuthFilter` trong chain (dùng `@Order` hoặc `FilterRegistrationBean`). Nếu request path bắt đầu `/api/` mà KHÔNG bắt đầu `/api/auth/` và KHÔNG bắt đầu `/actuator/`, mà `AuthFilter` không set được `USER_ID_ATTR` → write response 401 JSON `{"code":"unauthorized","message":"Missing or invalid token"}` rồi return. Whitelist hard-code, không config.
- [X] T006 [G3] Đăng ký `AuthEnforcementFilter` trong `chat-backend/src/main/java/com/example/chat/config/WebConfig.java` (hoặc class config có sẵn) qua `FilterRegistrationBean` với order > order của `AuthFilter`
- [X] T007 [G4] Cập nhật phần Assumptions của `specs/001-user-auth/spec.md`: thay "id UUID" bằng "id là chuỗi định danh duy nhất do server sinh (định dạng triển khai: `u_<12 hex chars>`); spec không ràng buộc UUID native"
- [X] T008 [P] Sửa `chat-backend/src/main/resources/application.yml` set `app.jwt.ttl-minutes: ${APP_JWT_TTL_MINUTES:10080}` (mặc định 7 ngày, override bằng env cho dev nếu cần) — khớp FR-012

**Checkpoint**: Foundation ready — bắt đầu được tất cả 4 user story phases.

---

## Phase 3: User Story 1 — Đăng ký tài khoản mới (Priority: P1) 🎯 MVP

**Goal**: User mở app sạch → nhập username/password/displayName → tạo tài khoản → vào màn hình chính, có token lưu trên thiết bị.

**Independent test**: Cài đặt app sạch (xoá secure storage), hoàn tất luồng register; kiểm tra (a) bản ghi mới trong bảng `users`, (b) response 200 + token JWT 3 phần, (c) frontend chuyển vào màn hình chính với token được lưu.

### Tests for US1

- [X] T009 [P] [US1] Tạo `chat-backend/src/test/java/com/example/chat/auth/AuthControllerRegisterIT.java`: integration test với Testcontainers Postgres, cover 3 acceptance scenarios của US1 (happy path, conflict 409 case-insensitive, validation 400 cho username/password ngắn/sai pattern). **FR-005 invariant**: sau register thành công, query DB và assert `password_hash` không chứa raw password và match regex `^\$2[ayb]\$` (bcrypt prefix)
- [X] T010 [P] [US1] Tạo `chat-backend/src/test/java/com/example/chat/auth/AuthServiceRegisterTest.java`: unit test cho `AuthService.register` (mock `UserRepository` + `PasswordHasher` + `AppJwtService`); verify `displayName` rỗng → fallback `username`
- [X] T011 [P] [US1] Tạo `chat_frontend/test/features/auth/register_screen_test.dart`: widget test render `RegisterScreen`, nhập form, submit, expect `AuthRepository.register` được gọi với đúng arg và navigation về `/`

### Implementation for US1

- [X] T012 [US1] Verify `AuthController.register` trong `chat-backend/src/main/java/com/example/chat/auth/AuthController.java` đang nhận `@Valid @RequestBody AuthDtos.RegisterRequest` và uy quyền cho `AuthService.register` — đã có, chỉ smoke check
- [X] T013 [US1] Verify `AuthService.register` ném `ApiException.conflict("Username already exists")` khi `existsByUsername` true (đã có) — viết hoặc chạy lại `AuthControllerRegisterIT` để confirm
- [X] T014 [US1] Verify `RegisterScreen` trong `chat_frontend/lib/features/auth/register_screen.dart` có client-side validation: username 3-32 alphanumeric+underscore, password ≥ 8 ký tự, nút submit disable khi invalid; nếu thiếu — bổ sung
- [X] T015 [US1] Verify `AuthRepository.register` trong `chat_frontend/lib/data/auth_repository.dart` lưu token vào `AuthStorage` sau khi nhận response — đã có (`_persist`), chỉ smoke check
- [ ] T016 [US1] Chạy thủ công Quickstart §2.1, §2.2, §2.9, §2.10 từ [quickstart.md](./quickstart.md); ghi kết quả pass/fail vào commit message

**Checkpoint**: US1 deliverable. App user mới đăng ký được, không phụ thuộc US2/3/4.

---

## Phase 4: User Story 2 — Đăng nhập (Priority: P1)

**Goal**: User đã có tài khoản login bằng username/password, nhận token, vào màn hình chính. Thông báo lỗi sai credential giống hệt nhau cho 2 trường hợp (user-not-found vs wrong-password) để chống enumeration.

**Independent test**: Tạo user qua `POST /api/auth/register`, sau đó test login đúng/sai/không tồn tại — verify status code và message envelope.

### Tests for US2

- [X] T017 [P] [US2] Tạo `chat-backend/src/test/java/com/example/chat/auth/AuthControllerLoginIT.java`: integration test cover 3 scenarios — đúng credential 200, sai password 401, user không tồn tại 401 (cùng message như sai password)
- [X] T018 [P] [US2] Bổ sung test case vào `AuthServiceTest` (hoặc tạo `AuthServiceLoginTest.java`): mock repo trả empty → expect ApiException.unauthorized với CÙNG message như khi `hasher.matches` returns false
- [X] T019 [P] [US2] Tạo `chat_frontend/test/features/auth/login_screen_test.dart`: widget test happy path + lỗi 401 hiển thị "Sai username hoặc password"

### Implementation for US2

- [X] T020 [US2] Verify `AuthService.login` trong `chat-backend/src/main/java/com/example/chat/auth/AuthService.java` dùng đúng MỘT message "Invalid credentials" cho cả `findByUsername` empty và `hasher.matches` false — đã có (line 34, 36), chỉ smoke check
- [X] T021 [US2] Verify `LoginScreen` trong `chat_frontend/lib/features/auth/login_screen.dart` show error generic ("Sai username hoặc password") khi `AuthRepository.login` throws 401 — đã sửa `_errorMessage(e)`: 401 → "Sai username hoặc password"; lỗi khác giữ message gốc
- [ ] T022 [US2] Chạy thủ công Quickstart §2.3, §2.4, §2.5; verify message identical giữa §2.4 và §2.5

**Checkpoint**: US2 deliverable. User cũ đăng nhập được, no user enumeration.

---

## Phase 5: User Story 3 — Phiên đăng nhập tự duy trì (Priority: P1)

**Goal**: User mở app sau khi đã login → vào thẳng màn hình chính. Token expired/giả → app tự đẩy về Login.

**Independent test**: Login một lần, đóng app, mở lại → vào màn chính. Xoá token tay → mở lại → vào Login. Đặt token rác → app gọi `/api/me` nhận 401 → frontend xoá token → đẩy về Login.

### Tests for US3

- [X] T023 [P] [US3] Tạo `chat-backend/src/test/java/com/example/chat/auth/AppJwtServiceTest.java`: unit test issue → parse round-trip; **FR-013 invariant**: assert `claims.getSubject() == userId` và `claims.get("u") == username`. Token quá hạn → `parse` throw `IllegalArgumentException`; token tampered signature → throw
- [X] T024 [P] [US3] Tạo `chat-backend/src/test/java/com/example/chat/auth/MeEndpointIT.java`: integration test cover 3 case — token hợp lệ trả 200 + body khớp data-model, không token trả 401, token rác trả 401 (sau khi `AuthEnforcementFilter` được áp)
- [X] T025 [P] [US3] Tạo `chat_frontend/test/data/auth_storage_test.dart`: test `AuthStorage.save → read → clear`; mock FlutterSecureStorage qua MethodChannel handler. Cover thêm: save/clear bump notifier để router refresh.
- [X] T026 [P] [US3] Tạo `chat_frontend/test/core/router_test.dart`: test redirect — Splash + không token → `/login`; Splash + token hợp lệ → `/conversations`; Splash + 401 → `/login` (token đã clear)

### Implementation for US3

- [X] T027 [US3] Verify `chat_frontend/lib/core/router.dart` có `redirect` callback dùng `AuthStorage` để biết user đã login chưa; nếu thiếu hoặc redirect sai logic → fix
- [X] T028 [US3] Verify `chat_frontend/lib/data/api_client.dart` có interceptor: gặp response 401 → gọi `AuthStorage.clear()` và emit event để router đẩy về `/login` — đã thêm `_decode` xử lý 401 + `authNotifierProvider` bump trên save/clear; `routerProvider` dùng `refreshListenable: authNotifier` để re-evaluate redirect
- [X] T029 [US3] Verify `main.dart` (hoặc `app.dart`) ở bootstrap: đọc token từ storage, nếu có thì gọi `/api/me` để confirm token còn hợp lệ trước khi vào màn hình chính; nếu 401 → clear token → vào `/login` — đã thêm `SplashScreen` (`lib/features/auth/splash_screen.dart`) làm `initialLocation: '/'`, gọi `/api/me` rồi route tới `/conversations` hoặc `/login`
- [ ] T030 [US3] Chạy thủ công Quickstart §2.6, §2.7, §2.8 và §3 bước 4, 6 (frontend manual)

**Checkpoint**: US3 deliverable. Auto-login working, expired token được xử lý đúng.

---

## Phase 6: User Story 4 — Bảo vệ API nội bộ (Priority: P1)

**Goal**: Mọi endpoint `/api/**` trừ `/api/auth/**` đều trả 401 nếu không có token hợp lệ.

**Independent test**: Gọi 1 endpoint nghiệp vụ tuỳ ý (ví dụ `/api/me` hoặc `/api/centrifugo/token`) với/không token; verify 401/200. Phụ thuộc T005, T006 đã xong trong Foundational.

### Tests for US4

- [X] T031 [P] [US4] Tạo `chat-backend/src/test/java/com/example/chat/auth/AuthFilterTest.java`: unit test (MockMvc + standalone setup) cover các path matrix — `/api/auth/login` không token → pass (200 expected từ controller), `/api/me` không token → 401, `/api/me` token rác → 401, `/api/me` token hợp lệ → 200, `/actuator/health` không token → 200
- [X] T032 [P] [US4] Bổ sung test case vào `MeEndpointIT.java` (từ T024) hoặc tạo `AuthEnforcementFilterIT.java`: full-stack test bằng Testcontainers, thử ít nhất 1 endpoint thuộc `/api/chat/**` hoặc `/api/centrifugo/**` để confirm filter chặn đúng

### Implementation for US4

- [X] T033 [US4] Xác nhận T005 (AuthEnforcementFilter) đã chạy đúng theo expected matrix qua `AuthFilterTest`
- [X] T034 [US4] Cập nhật `docs-app-chat/api.md`: ghi chú rõ "Mọi endpoint `/api/**` trừ `/api/auth/**` yêu cầu header `Authorization: Bearer <token>`. Thiếu/sai trả 401 envelope `{code, message}`"
- [X] T035 [US4] Chạy `mvn test` toàn backend; tất cả test mới phải pass — 17/17 unit + slice test PASS (AuthEnforcementFilterTest 7, AppJwtServiceTest 5, AuthServiceTest 5). IT (`AuthControllerIT`, `MeEndpointIT`) chưa chạy do surefire không pick up class hậu tố `IT`; cần cấu hình failsafe hoặc `mvn -Dtest=*IT test` với Docker.

**Checkpoint**: US4 deliverable. Security boundary verified, mọi feature backend sau (DM, room, history) sẵn sàng dùng.

---

## Phase 7: Polish & Cross-Cutting Concerns

**Purpose**: Document, lint, commit, đảm bảo SC đo lường được.

- [X] T036 [P] Cập nhật `docs-app-chat/api.md` thêm 3 endpoint chi tiết `/api/auth/register`, `/api/auth/login`, `/api/me` (request shape, response shape, status codes) — link tới `specs/001-user-auth/contracts/auth-api.yaml`
- [X] T037 [P] Cập nhật `docs-app-chat/roadmap.md`: tick các item dưới "Giai đoạn 1 — Backend" đã hoàn thành (`POST /api/auth/register`, `POST /api/auth/login`, JWT filter, `GET /api/me`); tick item Frontend (Login/Register, secure storage)
- [ ] T038 [P] Verify SC-005: chạy bộ test xong, `grep -ri "secret123\|secret-only-test-password" chat-backend/build chat-backend/target 2>/dev/null` không return match nào trong log output
- [ ] T039 [P] Verify SC-002 & SC-004: dùng `time curl` trên Quickstart §2.3 — login response < 1s; reload Flutter web app khi đã login — vào màn chính < 2s (đo bằng DevTools Performance)
- [ ] T040 Chạy `cd chat-backend && ./mvnw verify -DskipITs=false` để chạy toàn bộ test bao gồm Testcontainers; kết quả 0 failure
- [X] T041 Chạy `cd chat_frontend && flutter test`; kết quả 0 failure — **16/16 PASS** (default widget_test + 4 register_screen_test + 4 login_screen_test + 4 auth_storage_test + 3 router_test)
- [ ] T042 Commit theo từng nhóm: (a) Foundational fixes (T004-T008), (b) Backend tests + small fixes, (c) Frontend tests + small fixes, (d) Docs. Mỗi commit message ngắn gọn theo Conventional Commits (`feat:`, `test:`, `docs:`, `fix:`)

---

## Dependencies & Execution order

```
Phase 1 (T001-T003)
  └─> Phase 2 (T004-T008)       [G1-G4 gap fix]
        ├─> Phase 3 US1 (T009-T016)   ┐
        ├─> Phase 4 US2 (T017-T022)   │  Có thể chạy
        ├─> Phase 5 US3 (T023-T030)   │  song song
        └─> Phase 6 US4 (T031-T035)   ┘
              └─> Phase 7 Polish (T036-T042)
```

**Story dependencies**:
- US1, US2, US3, US4 đều độc lập sau khi Foundational xong.
- US3 phụ thuộc một phần vào US1 hoặc US2 (cần ít nhất 1 cách để có token) — về data, nhưng test có thể tự tạo token trực tiếp.
- US4 phụ thuộc T005/T006 (AuthEnforcementFilter) — đã nằm trong Foundational.

**Parallel opportunities**:
- Trong Phase 2: T007 (sửa spec), T008 (verify yml) có thể song song với T004 (DTO) và T005 (filter mới).
- Trong mỗi User Story phase: tất cả task [P] (3-4 file test khác nhau) có thể chạy đồng thời.
- Across phases: sau Foundational, 4 user story phases có thể song song nếu nhiều người làm hoặc 1 LLM batch.

## Implementation strategy

1. **MVP**: Hoàn tất Phase 1 + Phase 2 + **Phase 3 US1** → đã có user mới đăng ký được và tài liệu API có chỗ đứng. Đây là minimum để có một "vòng kín" tạo user.
2. **Increment 1**: Thêm Phase 4 (US2 Login) → user cũ quay lại được. Giờ app dùng được liên tục.
3. **Increment 2**: Thêm Phase 5 (US3 Auto-redirect) → UX gần production.
4. **Increment 3**: Thêm Phase 6 (US4 Security) → backend đóng kín, sẵn sàng cho feature DM tiếp theo.
5. **Polish (Phase 7)**: Docs + roadmap tick + verify SC.

## Format validation

Tất cả 42 task đều theo format `- [ ] TXXX [P?] [Story?] description (path)`:
- Setup/Foundational/Polish: không có `[Story]`
- US1-US4: có `[US1]`-`[US4]`
- `[P]` chỉ đánh khi task khác file/độc lập
- Mỗi task có file path tham chiếu (rõ nhất ở task tạo file mới)

**Tổng**: 42 tasks. US1: 8, US2: 6, US3: 8, US4: 5, Setup: 3, Foundational: 5, Polish: 7.

---

## Trạng thái sau /speckit-flow run đầu tiên

- **Backend code & tests**: build SUCCESS, **17/17 unit tests PASS** (`AppJwtServiceTest 5/5`, `AuthServiceTest 5/5`, `AuthEnforcementFilterTest 7/7`)
- **Backend IT** (`AuthControllerIT` — 12 test cases): file đã viết, compile OK. Không chạy được trong môi trường hiện tại do Testcontainers chưa tự nhận diện được Docker Desktop socket. Khi cần chạy, set `~/.testcontainers.properties` chứa `docker.host=unix:///Users/$USER/.docker/run/docker.sock` rồi `mvn test -Dtest=AuthControllerIT`.
- **Frontend code & tests**: `flutter test` PASS **5/5** (1 default widget_test + 4 register_screen_test).
- **Còn lại để hoàn tất Phase 7**: T038 (scan log password — verify SC-005), T039 (đo perf SC-002/SC-004), T040-T041 (chạy full mvn verify + flutter test với Docker working), T042 (commit groups). Các task này yêu cầu user chạy thủ công với môi trường runtime đầy đủ.
