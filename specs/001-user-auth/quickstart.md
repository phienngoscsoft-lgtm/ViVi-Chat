# Quickstart — User Authentication

**Feature**: 001-user-auth

Tài liệu này hướng dẫn cách thử feature auth từ đầu đến cuối bằng tay (smoke test thủ công).

## 1. Khởi động hạ tầng

```bash
# Postgres + Centrifugo + Redis
docker compose -f docker-compose.dev.yml up -d

# Backend (cùng dir gốc)
cd chat-backend
./mvnw spring-boot:run
# → http://localhost:8080
```

Backend sẽ tự chạy Flyway migration `V1__init.sql` (tạo bảng `users`).

## 2. Smoke test bằng curl

### 2.1. Đăng ký user mới

```bash
curl -i -X POST http://localhost:8080/api/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"username":"alice","password":"secret123","displayName":"Alice"}'
```

**Expect**: `HTTP/1.1 200 OK`, body chứa `{token, expiresIn, user: {id, username:"alice", displayName:"Alice", createdAt}}`. Token là JWT 3 đoạn ngăn cách bằng dấu `.`.

### 2.2. Đăng ký trùng username

```bash
curl -i -X POST http://localhost:8080/api/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"username":"ALICE","password":"otherpass","displayName":"Alice2"}'
```

**Expect**: `HTTP/1.1 409`, body `{"code":"conflict","message":"Username already exists"}`. Username khác hoa-thường vẫn phải bị reject (case-insensitive).

### 2.3. Đăng nhập

```bash
curl -i -X POST http://localhost:8080/api/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"alice","password":"secret123"}'
```

**Expect**: 200 + token mới. So với token lần register, token này có `iat` mới hơn.

### 2.4. Đăng nhập sai password

```bash
curl -i -X POST http://localhost:8080/api/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"alice","password":"wrong"}'
```

**Expect**: `HTTP/1.1 401`, body `{"code":"unauthorized","message":"Invalid credentials"}`.

### 2.5. Đăng nhập user không tồn tại

```bash
curl -i -X POST http://localhost:8080/api/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"ghost","password":"whatever"}'
```

**Expect**: `HTTP/1.1 401` với cùng message `Invalid credentials` như 2.4 (không leak user nào tồn tại).

### 2.6. Lấy thông tin user hiện tại

```bash
TOKEN="<paste token từ 2.3>"
curl -i http://localhost:8080/api/me -H "Authorization: Bearer $TOKEN"
```

**Expect**: 200 + `{id, username, displayName, createdAt}`. KHÔNG có `passwordHash`.

### 2.7. /api/me thiếu token

```bash
curl -i http://localhost:8080/api/me
```

**Expect**: `HTTP/1.1 401`.

### 2.8. /api/me với token giả

```bash
curl -i http://localhost:8080/api/me -H "Authorization: Bearer this.is.junk"
```

**Expect**: `HTTP/1.1 401`.

### 2.9. Validation — username sai pattern

```bash
curl -i -X POST http://localhost:8080/api/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"username":"ab","password":"secret123","displayName":"X"}'
```

**Expect**: `HTTP/1.1 400`, message rõ ràng về username quá ngắn / sai pattern.

### 2.10. Validation — password ngắn

```bash
curl -i -X POST http://localhost:8080/api/auth/register \
  -H 'Content-Type: application/json' \
  -d '{"username":"bob_z","password":"1234","displayName":"Bob"}'
```

**Expect**: `HTTP/1.1 400`, message rõ về password tối thiểu 8 ký tự.

## 3. Test frontend (thủ công)

```bash
cd chat_frontend
flutter pub get
flutter run -d chrome --web-port 5000
```

Kiểm tra theo bảng:

| Bước | Hành động | Expect |
|------|-----------|--------|
| 1 | Mở app lần đầu | Vào màn hình Login (vì secure storage trống) |
| 2 | Bấm "Đăng ký" | Chuyển sang `RegisterScreen` |
| 3 | Nhập username `bob_z`, password `12345678`, displayName `Bob`, submit | Vào màn hình chính. Token được lưu trong secure storage. |
| 4 | Đóng tab, mở lại app | Vào màn hình chính ngay (auto-redirect) |
| 5 | Logout (nếu có button) | Quay về Login. Storage trống. |
| 6 | Vào DevTools → xoá storage → reload | Quay về Login |
| 7 | Login với password sai | Form hiện lỗi "Sai username hoặc password" |

## 4. Test tự động (sẽ có sau `/speckit-implement`)

```bash
# Backend
cd chat-backend
./mvnw test                                  # unit + integration

# Frontend
cd chat_frontend
flutter test                                 # widget test
```

Khi `/speckit-implement` hoàn tất, các test sau phải pass:
- `AuthServiceTest`: register/login logic
- `AuthControllerIT`: end-to-end với Testcontainers Postgres
- `AppJwtServiceTest`: issue/parse, expired
- `AuthFilterTest`: protected/whitelisted paths
- `login_screen_test.dart`, `register_screen_test.dart`: widget render + submit flow

## 5. Tham chiếu

- Spec: [spec.md](./spec.md)
- Plan: [plan.md](./plan.md)
- Research decisions: [research.md](./research.md)
- Data model: [data-model.md](./data-model.md)
- API contract: [contracts/auth-api.yaml](./contracts/auth-api.yaml)
