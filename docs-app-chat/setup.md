# Hướng dẫn cài đặt & chạy local

## Yêu cầu

| Công cụ | Phiên bản đề xuất |
|---------|--------------------|
| JDK | 17+ |
| Maven | 3.9+ (hoặc dùng wrapper `./mvnw`) |
| Go | 1.22+ (để build Centrifugo từ source — tuỳ chọn) |
| Docker + Docker Compose | mới nhất |
| Flutter SDK | 3.11.5+ |
| Node | không bắt buộc |

## Bước 1 — Clone & cấu hình env

```bash
cd /Users/phiennv/my_projects/app-chat
cp .env.example .env   # sau đó sửa secret cho phù hợp
```

## Bước 2 — Khởi động Centrifugo (+ Redis)

Có 2 cách:

### Cách A: Docker Compose (khuyến nghị)
```bash
docker compose -f docker-compose.dev.yml up -d
```
- Centrifugo: http://localhost:8000 (admin pass `admin123`)
- Redis: localhost:6379

### Cách B: Chạy Centrifugo từ source
```bash
cd centrifugo
go run . --config=../centrifugo-config/config.json
```

> Lưu ý: `centrifugo-config/config.json` đang dùng HMAC secret demo. Trong production phải đổi và đọc từ env.

## Bước 3 — Chạy chat-backend (Spring Boot)

```bash
cd chat-backend
SERVER_PORT=9080 MANAGEMENT_SERVER_PORT=9081 mvn spring-boot:run
```

- Cổng: 9080 — các file `chat_frontend/env/dev*.json` đều trỏ cổng này. Mặc định
  trong `application.yml` (và `make backend`) vẫn là 8080, nhưng 8080 hay bị dịch vụ
  khác chiếm; chạy ở 8080 thì phải truyền `--dart-define=API_BASE_URL=http://localhost:8080`.
- Health: http://localhost:9080/api/health

## Bước 4 — Chạy Flutter

```bash
cd chat_frontend
flutter pub get
flutter run -d chrome      # hoặc -d ios / -d android / -d macos
```

## Bước 5 — Kiểm tra realtime

1. Vào admin Centrifugo http://localhost:8000 (mật khẩu `admin123`).
2. Publish thẳng qua Server API của Centrifugo (API key trong `centrifugo-config` / `.env`):
   ```bash
   curl -X POST http://localhost:8000/api/publish \
     -H "X-API-Key: $CENTRIFUGO_API_KEY" \
     -d '{"channel":"chat:demo","data":{"text":"hello"}}'
   ```
   (Endpoint `/api/test/publish` của backend đã bị gỡ — nó cho mọi người đã đăng nhập
   phát vào bất kỳ kênh nào, xem SEC-07.)
3. Subscribe `chat:demo` từ Flutter hoặc trình admin để thấy message bay về.

## Bước 6 — Khoá bucket attachment (feature 016, môi trường có sẵn dữ liệu)

Từ feature 016, bucket `chat-attachments` **không còn public** — mọi lượt tải đi qua
presigned GET URL ngắn hạn do backend cấp. Compose mới đã tự đặt `mc anonymous set none`,
nhưng môi trường tạo TRƯỚC feature 016 (volume MinIO cũ) phải tắt thủ công **một lần**:

```bash
docker run --rm --network app-chat_default minio/mc sh -c \
  "mc alias set local http://minio:9000 minioadmin minioadmin && mc anonymous set none local/chat-attachments"
```

Bucket `avatars` giữ nguyên public (ngoài phạm vi 016).

Sau khi backend chạy migration V41 (backfill tin nhắn cũ), kiểm tra không còn message
mồ côi trước khi khoá bucket production:

```sql
SELECT count(*) FROM messages
WHERE metadata->>'attachment_url' IS NOT NULL
  AND metadata->>'attachment_id' IS NULL;  -- phải = 0
```

Biến env liên quan: `APP_STORAGE_DOWNLOAD_URL_TTL_MINUTES` (mặc định 15),
`APP_ATTACHMENT_ORPHAN_HOURS` (24), `APP_ATTACHMENT_GC_CRON`.

> Lưu ý mobile/LAN: presigned URL ký theo host — `APP_STORAGE_PUBLIC_BASE_URL` phải là
> host mà thiết bị thật truy cập được (vd `http://192.168.1.10:9000/chat-attachments`),
> không thể rewrite host phía client sau khi ký.

## Chạy trên điện thoại Android THẬT

Máy ảo và máy thật cần cấu hình khác nhau — `10.0.2.2` là địa chỉ **chỉ máy ảo hiểu**
(bí danh trỏ về máy đang chạy backend). Cắm máy thật mà dùng `env/dev-android.json`
thì không gọi được API lẫn realtime.

**Cách 1 — qua cáp USB (không cần cùng Wi-Fi).** Mở đường cho điện thoại gọi
`localhost` về máy dev, rồi chạy với `env/dev.json`:

```bash
adb -s <device-id> reverse tcp:9080 tcp:9080
adb -s <device-id> reverse tcp:8000 tcp:8000
adb -s <device-id> reverse tcp:9000 tcp:9000
cd chat_frontend && flutter run -d <device-id> --dart-define-from-file=env/dev.json
```

Lấy `<device-id>` bằng `adb devices`. Ba lệnh `reverse` mất khi rút cáp — cắm lại
phải chạy lại. Cần cả cổng 9000 (MinIO) nếu muốn xem ảnh/tệp, và khi đó
`APP_STORAGE_PUBLIC_BASE_URL` / `APP_AVATAR_PUBLIC_BASE_URL` trong `.env` phải là
`http://localhost:9000/...` (presigned URL ký theo host — xem mục Troubleshooting).

**Cách 2 — qua Wi-Fi.** Điện thoại và máy dev cùng mạng; sửa `env/dev-lan.json` cho
khớp IP hiện tại của máy dev (`ipconfig getifaddr en0`), rồi chạy với file đó. Cách
này sống qua việc rút cáp, hợp khi cần thử thông báo đẩy lúc tắt màn hình.

> Địa chỉ realtime lấy ở đâu: bản **debug** dùng `CENTRIFUGO_WS_URL` trong file env
> nếu có; bản **release** luôn nghe địa chỉ máy chủ trả kèm token, nên
> `CENTRIFUGO_WS_URL` trong `env/prod.json` không có tác
> dụng. Luật đầy đủ nằm ở `chat_frontend/lib/services/centrifugo_ws_url.dart`.

## Troubleshooting

- **Backend báo "Connection refused: localhost:8000"**: Centrifugo chưa chạy hoặc khác cổng. Kiểm tra `centrifugo.api-url` trong `application.yml`.
- **JWT bị Centrifugo reject**: Sai `hmac-secret` — phải khớp giữa `application.yml` và `centrifugo-config/config.json`.
- **Máy thật Android không kết nối được realtime**: app đang dùng địa chỉ của máy ảo. Chạy với `env/dev.json` (kèm `adb reverse`) hoặc `env/dev-lan.json` — xem mục "Chạy trên điện thoại Android THẬT" ở trên.
- **macOS hỏi mật khẩu máy "ViVi Chat wants to access key …flutter_secure_storage_service…" và app đứng màn hình đen**: mục Keychain đó do một bản ký bằng chứng chỉ khác tạo ra (vd bản debug ký chứng chỉ cá nhân, bản DMG ký Developer ID). Nhập mật khẩu máy rồi bấm **Always Allow** cho từng mục. Bản debug trên macOS nay lưu sang mục `flutter_secure_storage_service_debug` và thư mục `hive_debug` riêng (xem `chat_frontend/lib/services/app_secure_storage.dart`) nên hai bản không còn giành nhau — đổi lại bản debug có phiên đăng nhập riêng.
- **CORS error trên Flutter web**: Thêm origin của Flutter (vd `http://localhost:5000`) vào `client.allowed_origins` trong `centrifugo-config/config.json`, và config CORS Spring Boot.
- **Ảnh/file không hiển thị trên Android emulator / thiết bị thật (iOS simulator vẫn OK) — feature 016**: presigned URL ký theo Host; client KHÔNG được rewrite `localhost` → `10.0.2.2` trên URL đã ký (chữ ký vô hiệu → 403). Sửa bằng cách đặt trong `.env`:
  ```bash
  APP_STORAGE_PUBLIC_BASE_URL=http://<LAN-IP-máy-dev>:9000/chat-attachments   # vd http://192.168.0.106:9000/...
  ```
  rồi restart backend. LAN IP truy cập được từ Android emulator (NAT), iOS simulator lẫn web. Lấy IP: `ipconfig getifaddr en0` (macOS).
