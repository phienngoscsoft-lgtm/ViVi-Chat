# Phase 0 — Research

**Feature**: 001-user-auth
**Created**: 2026-05-14

Tài liệu này tổng hợp các quyết định kỹ thuật và lý do chọn cho từng dimension chưa được spec ấn định hoàn toàn. Mỗi mục theo định dạng: Decision / Rationale / Alternatives considered.

---

## R1. Token format & ký

- **Decision**: JWT HS256, secret 256-bit từ env `APP_JWT_SECRET`, TTL mặc định 7 ngày, cấu hình qua `APP_JWT_TTL_MINUTES` (mặc định hiện tại là 60 phút trong `application.yml` — sẽ tăng lên 10080 phút = 7 ngày để khớp spec).
- **Rationale**: HS256 đủ cho mô hình monolith 1 backend phát token cho 1 client; không cần JWKS phân tán. Spec đã ấn định trong Input.
- **Alternatives**:
  - RS256 → cần keypair, infra cấp phép — overkill cho v1.
  - Opaque token + Redis session → cần persist + hit DB mỗi request → tăng độ trễ + complexity, không cần thiết khi chưa có yêu cầu revoke server-side.

## R2. Password hashing

- **Decision**: BCrypt cost factor 10 (default của `BCryptPasswordEncoder`).
- **Rationale**: Cost 10 ~ 100ms trên máy hiện đại — đủ chậm để chống brute-force, đủ nhanh để giữ SC-002 (<1s login). Đã có `spring-security-crypto` trong POM.
- **Alternatives**:
  - Argon2id → tốt hơn về memory-hard, nhưng `spring-security-crypto` Argon2 cần thư viện thêm và tốn nhiều RAM hơn — không cần ở v1.
  - PBKDF2 → kém hơn bcrypt về resistance, không có lý do chọn.
  - Cost 12+ → có thể đẩy register lên >300ms, sẽ xem xét khi sang giai đoạn 5.

## R3. JWT library

- **Decision**: jjwt 0.12.x (đã có sẵn trong POM).
- **Rationale**: API typed, dễ verify expiration + signature. Đã tích hợp.
- **Alternatives**: Auth0 java-jwt, Nimbus JOSE+JWT — không có lý do đổi.

## R4. Cách enforce auth ở filter

- **Decision**: Nâng cấp `AuthFilter` (hoặc thêm `AuthEnforcementFilter` đứng sau) để: nếu request path bắt đầu bằng `/api/` và KHÔNG bắt đầu bằng `/api/auth/`, KHÔNG bắt đầu bằng `/actuator/`, mà thiếu/sai token → ghi response 401 JSON `{code, message}` rồi dừng chain. Whitelist được hard-code trong filter (đơn giản, dễ test).
- **Rationale**:
  - Đơn giản hơn full Spring Security cho 1 use-case duy nhất (Bearer JWT, single principal type).
  - Tránh phải dựng `SecurityFilterChain` + `AuthenticationProvider` + `JwtDecoder` của Spring Security 6 — học phí cao, gain thấp ở v1.
  - Có thể nâng cấp Spring Security ở giai đoạn 5 (rate-limit, MFA, OAuth) mà không phải đập đi tất cả.
- **Alternatives**:
  - Full Spring Security với `JwtAuthenticationConverter` → đúng kiểu chuẩn, nhưng phải config CSRF (disable), CORS (đã có `WebConfig`), session-stateless, exception handler tách biệt. Overkill v1.
  - Mỗi controller tự đọc `@RequestAttribute(USER_ID_ATTR)` rồi throw 401 → đang là cách hiện tại nhưng dễ quên ở controller mới → KHÔNG đáp ứng FR-010 mặc định.

## R5. Error envelope

- **Decision**: Tái dùng `common/ApiError` đã có; format `{"code": "<symbol>", "message": "<human>", "details": [...]}`.
  - 400 cho validation lỗi (Bean Validation → `MethodArgumentNotValidException`).
  - 401 cho missing/invalid token và sai credential.
  - 404 cho `/api/me` khi user trong token không còn tồn tại.
  - 409 cho duplicate username.
- **Rationale**: Nhất quán với phần còn lại của API. Avoid leak stack trace.
- **Alternatives**: RFC 7807 Problem Details — đẹp hơn nhưng client hiện tại đang đọc shape cũ; defer cho giai đoạn 5.

## R6. User ID format

- **Decision**: Giữ nguyên format `u_<12 hex>` (varchar(40) trong DB), không đổi sang UUID native.
- **Rationale**:
  - Code repository, client mobile, các foreign key trong `conversations`, `messages` đều đã dùng định dạng này.
  - 12 hex = 48 bit ngẫu nhiên, đủ cho v1 (~1k user, collision prob ~ 1.7e-12).
  - Spec ở Requirements chỉ nói "định danh duy nhất, không đổi" — định dạng cụ thể là chi tiết kỹ thuật. Phần "id UUID" trong Input là gợi ý, không phải ràng buộc nghiệp vụ.
- **Alternatives**: UUIDv7 → đẹp về thứ tự thời gian, nhưng phải migrate cả schema và client. Defer.

## R7. Username case-insensitive matching

- **Decision**: Storage giữ nguyên hoa-thường user nhập; uniqueness và lookup dùng `LOWER(username)`. Đã có index `idx_users_username_lower` trong migration.
- **Rationale**: Spec FR-002 + edge case. Index đã có → tra cứu O(log n).
- **Alternatives**: Lưu lowercase → mất chữ hoa hiển thị; reject mixed-case khi đăng ký → UX khó chịu.

## R8. Frontend secure storage

- **Decision**: `flutter_secure_storage` cho mobile (Keychain/Keystore); web không có secure storage thật nên dùng `sessionStorage` qua adapter — token chỉ tồn tại trong tab.
- **Rationale**: Spec FR-015 yêu cầu "kho lưu trữ an toàn của hệ điều hành". Trên mobile có cái đó; trên web không có → trade-off chấp nhận: nếu user đóng tab thì phải login lại trên web.
- **Alternatives**: `shared_preferences` → KHÔNG được vì không mã hoá → vi phạm FR-015 ở mobile.

## R9. Frontend route guard

- **Decision**: Dùng `go_router` `redirect` callback: nếu `!hasValidToken && location != '/login' && location != '/register'` → redirect `/login`; nếu `hasValidToken && location ∈ {/login, /register}` → redirect `/`.
- **Rationale**: `go_router` đã có sẵn trong project (xem `lib/core/router.dart`). Redirect tập trung một chỗ — dễ test, dễ refactor.
- **Alternatives**: Wrap mỗi screen trong `AuthGuard` widget → rải rác, dễ sót.

## R10. Khi token bị backend từ chối

- **Decision**: `api_client.dart` interceptor: nếu response 401 → xoá token khỏi storage + emit event `unauthorized`; router listener bắt event → đẩy về `/login`.
- **Rationale**: Centralized, không cần mỗi screen tự xử 401.
- **Alternatives**: Mỗi repo tự `catch` 401 → trùng lặp, dễ quên.

## R11. Test strategy

- **Decision**:
  - **Contract test** (MockMvc, không cần DB): xác minh status code + JSON shape cho 4 endpoint với inputs hợp lệ/sai.
  - **Integration test** (Testcontainers Postgres 16): xác minh end-to-end register → login → me, kèm uniqueness và case-insensitive.
  - **Unit test**: `AppJwtService` (issue+parse round-trip, expired token), `PasswordHasher` (hash != original, matches verify).
  - **Frontend widget test**: render `LoginScreen` → submit → mock `AuthRepository` trả về kết quả → expect navigation.
- **Rationale**: Đủ kim tự tháp tối thiểu mà không tốn nhiều giờ chạy CI.
- **Alternatives**: WireMock cho backend external → không cần (auth không gọi external service).

## R12. JWT secret cho test

- **Decision**: `application-test.yml` đặt `APP_JWT_SECRET=test-secret-32-bytes-long-enough!` (đủ 256-bit).
- **Rationale**: Tránh chia sẻ secret dev/test/prod.
