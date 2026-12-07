# Quickstart — Avatar feature (dev verify)

**Feature**: 015-avatar-user-group · **Date**: 2026-05-22

Hướng dẫn dev verify nhanh end-to-end sau khi implement xong (1 trang).

## 0. Tiền đề

- Đã clone repo và checkout branch `015-avatar-user-group`.
- Đã có `.env` (copy từ `.env.example`), với các biến MinIO/Postgres/Centrifugo.

## 1. Khởi động hạ tầng

```bash
make up                    # docker compose up: postgres + redis + centrifugo + minio
docker compose ps          # kiểm tra 4 service đều healthy
```

Nếu lần đầu, tạo bucket `avatars` và set policy public-read:

```bash
docker compose exec minio sh -c '
  mc alias set local http://localhost:9000 "$MINIO_ROOT_USER" "$MINIO_ROOT_PASSWORD" &&
  mc mb -p local/avatars &&
  mc anonymous set download local/avatars
'
```

(Phương án thay thế: backend có thể auto-create bucket lần đầu chạy — tuỳ implement.)

## 2. Chạy backend + frontend

```bash
make backend               # mvn spring-boot:run — :8080
make frontend              # flutter run -d chrome — :5173 hoặc tương đương
```

Đợi backend in `Started ChatApplication ... seconds`.

## 3. Smoke test bằng curl

Đăng nhập lấy JWT (giả định user `alice` đã tồn tại):

```bash
TOKEN=$(curl -s -X POST http://localhost:8080/api/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"username":"alice","password":"secret123"}' | jq -r .token)
```

Upload avatar user:

```bash
curl -s -X POST http://localhost:8080/api/me/avatar \
  -H "Authorization: Bearer $TOKEN" \
  -F "file=@./sample-512.jpg" | jq .
```

Kỳ vọng response:
```json
{
  "smallUrl":  "http://localhost:9000/avatars/user/.../64.jpg",
  "mediumUrl": "http://localhost:9000/avatars/user/.../128.jpg",
  "largeUrl":  "http://localhost:9000/avatars/user/.../256.jpg",
  "xlargeUrl": "http://localhost:9000/avatars/user/.../512.jpg"
}
```

Verify ảnh truy cập được không cần auth:
```bash
curl -I http://localhost:9000/avatars/user/.../128.jpg   # 200 OK, Content-Type: image/jpeg
```

Verify response `/api/me` đã có `avatar`:
```bash
curl -s http://localhost:8080/api/me -H "Authorization: Bearer $TOKEN" | jq .avatar
```

## 4. Realtime test

- Mở Chrome window A đăng nhập user `alice`, vào DM với `bob`.
- Mở Chrome window B đăng nhập `bob`, mở cùng DM.
- Trên window A, vào trang Hồ sơ → "Đổi ảnh đại diện" → chọn ảnh JPG.
- ✅ Trên window B, avatar của alice trong header DM cập nhật trong ≤ 5 giây mà không reload.

## 5. Validate failure cases

```bash
# Sai format
curl -s -X POST http://localhost:8080/api/me/avatar \
  -H "Authorization: Bearer $TOKEN" \
  -F "file=@./sample.pdf"           # 400 UNSUPPORTED_MEDIA_TYPE

# Quá lớn
dd if=/dev/urandom of=big.jpg bs=1M count=6
curl -s -X POST http://localhost:8080/api/me/avatar \
  -H "Authorization: Bearer $TOKEN" \
  -F "file=@./big.jpg"              # 400 FILE_TOO_LARGE
```

## 6. Permission test (room avatar)

Tạo nhóm với alice là admin, charlie là member.

```bash
# Charlie (member) cố upload avatar room → 403
curl -s -X POST http://localhost:8080/api/rooms/$ROOM_ID/avatar \
  -H "Authorization: Bearer $TOKEN_CHARLIE" \
  -F "file=@./sample.jpg"   # 403 FORBIDDEN

# Alice (admin) upload OK → 200
curl -s -X POST http://localhost:8080/api/rooms/$ROOM_ID/avatar \
  -H "Authorization: Bearer $TOKEN_ALICE" \
  -F "file=@./sample.jpg"   # 200, trả AvatarDto
```

## 7. GC verify (tùy chọn)

Set trong `application-dev.yml`:
```yaml
app:
  avatar:
    gc:
      grace-period: 10s
      cron: "*/30 * * * * *"   # mỗi 30 giây cho dev
```

- Upload avatar 2 lần liên tiếp (avatar cũ → trashed).
- Đợi 40 giây.
- Kiểm tra `mc ls local/avatars/user/.../` → object cũ đã biến mất.

## 8. Test tự động

```bash
cd chat-backend && ./mvnw test          # unit + IT (Testcontainers PG + MinIO)
cd chat_frontend && flutter test        # widget + repository tests
```

Tất cả phải xanh trước khi raise PR.

## 9. Lỗi thường gặp

| Triệu chứng | Khả năng | Giải pháp |
|---|---|---|
| 403 từ MinIO khi GET avatar | Bucket chưa set anonymous read | Chạy lại `mc anonymous set download local/avatars` |
| Frontend hiện chữ cái dù backend trả URL | `AvatarWidget` chưa được cập nhật để ưu tiên URL | Kiểm tra `core/widgets/avatar_widget.dart` |
| Avatar không cập nhật realtime | Centrifugo channel chưa subscribe / event không match | DevTools → tab Network → WS frame; kiểm tra `centrifugo_service.dart` đã handle `avatar_updated` chưa |
| GC không xoá object | `deleted_at` không được set khi upload mới | Kiểm tra `AvatarService.uploadUserAvatar` có gọi `trash(oldActive)` không |
