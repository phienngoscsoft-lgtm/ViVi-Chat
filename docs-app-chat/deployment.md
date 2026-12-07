# Hướng dẫn chạy: môi trường Dev & Production

Tài liệu này hướng dẫn cách chạy toàn bộ hệ thống **app-chat** trên 2 môi trường:

- **Dev (local)** — chạy trực tiếp trên máy lập trình, backend + frontend chạy ngoài Docker, chỉ hạ tầng (Centrifugo/Redis/Postgres/MinIO) nằm trong Docker.
- **Production (VPS)** — toàn bộ đóng gói bằng Docker Compose, Nginx làm cổng vào duy nhất, có SSL.

Kiến trúc 3 thành phần (chi tiết: [architecture.md](architecture.md)):

```
chat_frontend (Flutter)  ⇄  chat-backend (Spring Boot :8080)  ⇄  centrifugo (:8000)
                                     │
                    Postgres :5432 · Redis :6379 · MinIO :9000/:9001
```

---

## 1. So sánh nhanh 2 môi trường

| Tiêu chí | Dev (local) | Production (VPS) |
|----------|-------------|------------------|
| File compose | `docker-compose.dev.yml` | `docker-compose.prod.yml` |
| File env | `.env` (copy từ `.env.example`) | `.env` (copy từ `.env.prod.example`) |
| Backend | Chạy trực tiếp `mvn spring-boot:run` | Docker build từ `chat-backend/Dockerfile` |
| Frontend | `flutter run -d chrome` (hot reload) | `flutter build web` → copy vào `frontend-dist/`, phục vụ qua Nginx |
| Cổng public | Mở trực tiếp (8080, 8000, 5432...) | Chỉ Nginx (80/443); các service bind `127.0.0.1` |
| Protocol | `http://` + `ws://` | `https://` + `wss://` (Let's Encrypt) |
| Secret | Placeholder demo, không cần mạnh | Bắt buộc random, tối thiểu 32 bytes |
| Centrifugo engine | Memory | Redis (scale được) |

---

## 2. Yêu cầu công cụ

| Công cụ | Phiên bản | Dev | Prod |
|---------|-----------|-----|------|
| Docker + Docker Compose | mới nhất | ✅ | ✅ |
| JDK | 17+ | ✅ | ❌ (build trong Docker) |
| Maven | 3.9+ (hoặc `./mvnw`) | ✅ | ❌ |
| Flutter SDK | 3.11.5+ | ✅ | ✅ (để build web) |
| Go | 1.22+ | Tùy chọn | ❌ |

---

## 3. Chạy môi trường DEV (local)

### Bước 1 — Cấu hình env

```bash
cd /Users/phiennv/my_projects/app-chat
cp .env.example .env
# Với dev có thể giữ nguyên các placeholder mặc định
```

### Bước 2 — Khởi động hạ tầng (Centrifugo + Redis + Postgres + MinIO)

```bash
make up
# tương đương: docker compose -f docker-compose.dev.yml up -d
```

Sau khi chạy:

| Service | Địa chỉ | Ghi chú |
|---------|---------|---------|
| Centrifugo | http://localhost:8000 | Admin UI (bật `--admin.enabled`) |
| Redis | localhost:6379 | |
| Postgres | localhost:5432 | user/pass/db mặc định: `chat` |
| MinIO API | http://localhost:9000 | |
| MinIO Console | http://localhost:9001 | user/pass: `minioadmin` |

> Container `minio-init` tự tạo sẵn 2 bucket `chat-attachments` và `avatars` (public-read) rồi thoát.

Xem log Centrifugo: `make logs`. Dừng hạ tầng: `make down`.

### Bước 3 — Chạy backend (Spring Boot)

```bash
make backend
# hoặc: cd chat-backend && ./mvnw spring-boot:run
```

- Cổng: **8080**
- Health check: http://localhost:8080/api/health

> **Firebase push (tùy chọn):** để trống `FIREBASE_CREDENTIALS` trong `.env` để chạy Mock Mode, hoặc đặt file key tại `chat-backend/src/main/resources/firebase-service-account.json`.
>
> **Push VoIP cho iPhone (tùy chọn):** để iPhone đổ chuông cuộc gọi khi app đã tắt, điền thêm `APNS_KEY_BASE64`, `APNS_KEY_ID`, `APNS_TEAM_ID` trong `.env` — xem [handover-macos-ios.md](handover-macos-ios.md) mục 3.3. Để trống thì iPhone chỉ đổ chuông khi app đang mở.

### Bước 4 — Chạy frontend (Flutter)

```bash
make frontend
# hoặc: cd chat_frontend && flutter pub get && flutter run -d chrome
```

Mặc định frontend trỏ về `http://localhost:8080` (API) và `ws://localhost:8000/connection/websocket` (xem [chat_frontend/lib/core/env.dart](../chat_frontend/lib/core/env.dart)). Không cần truyền thêm biến khi chạy local.

Chạy trên nền tảng khác: `flutter run -d ios | -d android | -d macos`.

### Bước 5 — Kiểm tra realtime

```bash
curl -X POST http://localhost:8000/api/publish \
  -H "X-API-Key: $CENTRIFUGO_API_KEY" \
  -d '{"channel":"chat:demo","data":{"text":"hello"}}'
```

Subscribe kênh `chat:demo` từ admin Centrifugo (http://localhost:8000) hoặc từ Flutter để thấy message realtime.

---

## 4. Chạy môi trường PRODUCTION (VPS + Docker + Nginx)

Ở prod, **tất cả** chạy trong Docker qua `docker-compose.prod.yml`. Nginx là cổng public duy nhất; mọi service nội bộ bind `127.0.0.1` nên không lộ ra Internet.

### Bước 1 — Chuẩn bị server

- VPS Linux có Docker + Docker Compose.
- Domain đã trỏ về IP server (ví dụ `chat.sync.greentomatoes.online`).
- Mở firewall cổng **80** và **443**.

### Bước 2 — Cấu hình env production

```bash
cp .env.prod.example .env
```

Sửa `.env` — **bắt buộc thay toàn bộ secret bằng chuỗi ngẫu nhiên**:

```bash
# Tạo secret ngẫu nhiên tối thiểu 32 bytes:
openssl rand -hex 32
```

Các biến quan trọng cần đổi:

| Biến | Ý nghĩa |
|------|---------|
| `APP_JWT_SECRET` | Khóa ký JWT của app |
| `CENTRIFUGO_HMAC_SECRET` | Khóa ký JWT Centrifugo (phải khớp với backend) |
| `CENTRIFUGO_API_KEY` | API key gọi Centrifugo HTTP API |
| `POSTGRES_PASSWORD` / `REDIS_PASSWORD` / `MINIO_ROOT_PASSWORD` | Mật khẩu hạ tầng |
| `APP_CORS_ALLOWED_ORIGINS` | `https://chat.yourdomain.com` (domain frontend) |
| `CENTRIFUGO_WS_URL` | `wss://chat.yourdomain.com/connection/websocket` |
| `APP_STORAGE_PUBLIC_BASE_URL` | `https://chat.yourdomain.com/attachments` |
| `APP_AVATAR_PUBLIC_BASE_URL` | `https://chat.yourdomain.com/avatars` |

### Bước 3 — Đặt domain đúng vào Nginx

Sửa [nginx.conf](../nginx.conf) thay `chat.sync.greentomatoes.online` bằng domain của bạn ở cả `server_name` lẫn đường dẫn chứng chỉ SSL.

### Bước 4 — Chứng chỉ SSL (Let's Encrypt)

Nginx container đọc chứng chỉ từ host qua volume `/etc/letsencrypt`. Cấp chứng chỉ trên host trước:

```bash
sudo certbot certonly --standalone -d chat.yourdomain.com
```

> Nếu chưa có SSL, có thể tạm chạy chỉ block `server` cổng 80 trong `nginx.conf` rồi bổ sung 443 sau.

> **Nếu nginx đã chạy rồi** thì phải `docker compose stop nginx` trước — nó đang giữ cổng 80, mà `--standalone` cũng cần đúng cổng đó, nếu không certbot báo `Address already in use`.

**Đặt gia hạn tự động ngay** — chứng chỉ hết hạn sau 90 ngày và hết hạn là đứt cả web lẫn app mobile/desktop. Hai hook dưới đây nhường cổng 80 cho certbot rồi bật lại nginx (`start` cũng chính là bước nạp cert mới — nginx đọc chứng chỉ một lần lúc khởi động, mount `/etc/letsencrypt` là read-only nên file mới trên host không tự có hiệu lực):

```bash
sudo mkdir -p /etc/letsencrypt/renewal-hooks/pre /etc/letsencrypt/renewal-hooks/post
```

```bash
printf '#!/bin/sh\ncd /opt/app-chat && docker compose stop nginx\n' | sudo tee /etc/letsencrypt/renewal-hooks/pre/app-chat-stop-nginx.sh
```

```bash
printf '#!/bin/sh\ncd /opt/app-chat && docker compose start nginx\n' | sudo tee /etc/letsencrypt/renewal-hooks/post/app-chat-start-nginx.sh
```

```bash
sudo chmod +x /etc/letsencrypt/renewal-hooks/pre/app-chat-stop-nginx.sh /etc/letsencrypt/renewal-hooks/post/app-chat-start-nginx.sh
```

Hook chỉ chạy khi cert còn dưới 30 ngày, nên khoảng 60 ngày mới có một lần nginx dừng ~15 giây. Muốn ghim giờ downtime về đêm thì thêm override cho `certbot.timer` (`sudo systemctl edit certbot.timer`), dòng `OnCalendar=` rỗng ở đầu là bắt buộc để xoá lịch mặc định:

```
[Timer]
OnCalendar=
OnCalendar=*-*-* 03:00:00
RandomizedDelaySec=1800
```

Bộ cài on-premise (`install.sh`) đã làm sẵn cả ba việc này — xem [deploy-runbook-onprem.md](deploy-runbook-onprem.md) mục H1.

### Bước 5 — Firebase key (nếu dùng push notification)

Đặt file `firebase-service-account.json` ở **thư mục gốc** repo (cạnh `docker-compose.prod.yml`). File này được mount vào container backend tại `/app/firebase-service-account.json`. **KHÔNG commit file này lên Git.**

### Bước 6 — Build frontend web cho prod

Frontend được build sẵn thành static web rồi Nginx phục vụ từ thư mục `frontend-dist/`:

```bash
make frontend-build-prod
```

Lệnh này build với domain production rồi copy vào `frontend-dist/`:

```bash
flutter build web --release \
  --dart-define=API_BASE_URL=https://chat.yourdomain.com \
  --dart-define=CENTRIFUGO_WS_URL=wss://chat.yourdomain.com/connection/websocket
```

> Nếu domain khác `chat.sync.greentomatoes.online`, hãy sửa target `frontend-build-prod` trong [Makefile](../Makefile) hoặc chạy lệnh `flutter build web` thủ công với domain của bạn.

### Bước 7 — Khởi động toàn bộ stack

```bash
docker compose -f docker-compose.prod.yml up -d --build
```

- `--build` để Docker tự build image backend từ `chat-backend/Dockerfile` (multi-stage: Maven build → JRE run).
- Postgres/Redis/MinIO có healthcheck; backend chờ Postgres + MinIO healthy mới khởi động.
- `minio-init` tự tạo bucket `chat-attachments` + `avatars`.

Kiểm tra trạng thái & log:

```bash
docker compose -f docker-compose.prod.yml ps
docker compose -f docker-compose.prod.yml logs -f backend
docker compose -f docker-compose.prod.yml logs -f nginx
```

### Bước 8 — Xác minh

- Frontend: `https://chat.yourdomain.com`
- API health: `https://chat.yourdomain.com/api/health`
- WebSocket: `wss://chat.yourdomain.com/connection/websocket`

Nginx định tuyến (chi tiết trong [nginx.conf](../nginx.conf)):

| Đường dẫn | Đích |
|-----------|------|
| `/` | Frontend SPA (`frontend-dist`) |
| `/api/` | Backend `:8080` |
| `/connection/websocket` | Centrifugo `:8000` |
| `/attachments/`, `/chat-attachments/` | MinIO bucket `chat-attachments` |
| `/avatars/` | MinIO bucket `avatars` |

---

## 5. Frontend — chạy chi tiết cho Web / Mobile / Desktop

Frontend là app Flutter chạy trên nhiều nền tảng từ **cùng một codebase**. Thứ **duy nhất** thay đổi giữa các cách chạy là FE trỏ tới backend nào và bằng **URL gì** — vì "localhost" trên mỗi nền tảng lại có ý nghĩa khác nhau.

### 5.1. Ba profile môi trường (file `env/*.json`)

App đọc 2 biến khi build/run (xem [chat_frontend/lib/core/env.dart](../chat_frontend/lib/core/env.dart)). Đã đóng gói sẵn thành file để khỏi gõ `--dart-define` dài dòng:

| File | Trỏ tới backend | Dùng cho |
|------|-----------------|----------|
| [env/dev.json](../chat_frontend/env/dev.json) | `http://localhost:8080` | Web, Desktop, **iOS Simulator** (chung máy với backend) |
| [env/dev-android.json](../chat_frontend/env/dev-android.json) | `http://10.0.2.2:8080` | **Máy ảo Android** (10.0.2.2 = "localhost của máy host") |
| [env/prod.json](../chat_frontend/env/prod.json) | `https://chat.sync.greentomatoes.online` | Mọi bản build release trỏ server thật |

Mọi lệnh bên dưới chỉ khác nhau ở `--dart-define-from-file=<file>`.

> Các URL này **không phải secret**, commit vào Git bình thường. Đổi domain trong `env/prod.json` nếu bạn dùng domain khác.

### 5.2. Bảng URL vàng — dùng URL nào cho nền tảng nào

Đây là bảng quan trọng nhất. Chọn đúng dòng theo **nơi FE chạy** và **nơi backend chạy**:

| FE chạy ở đâu | Backend DEV (trên máy bạn) | Backend PROD (đã deploy) |
|---------------|----------------------------|--------------------------|
| Web (Chrome cùng máy) | `env/dev.json` (localhost) | `env/prod.json` |
| Desktop (macOS/Win/Linux, cùng máy) | `env/dev.json` (localhost) | `env/prod.json` |
| iOS Simulator | `env/dev.json` (localhost) | `env/prod.json` |
| **Máy ảo Android** | `env/dev-android.json` (10.0.2.2) | `env/prod.json` |
| **Điện thoại thật (Android/iOS)** | IP LAN của máy (vd `192.168.0.106`) | `env/prod.json` |

> **Vì sao?** Web/desktop/iOS-Simulator dùng chung network với máy → `localhost` trỏ đúng backend. Máy ảo Android chạy trong network riêng → phải dùng `10.0.2.2`. Điện thoại thật ở mạng WiFi → phải dùng IP LAN của máy tính.

### 5.3. Chuẩn bị (làm 1 lần)

```bash
cd /Users/phiennv/my_projects/app-chat/chat_frontend
flutter pub get
flutter devices        # xem thiết bị/emulator nào đang sẵn sàng
```

> **Quan trọng:** Với môi trường DEV, **backend phải chạy trước** (mục 3: `make up` rồi `make backend`). Với PROD thì backend đã deploy sẵn (mục 4).

---

### 5.4. WEB

**Chạy DEV (hot reload):**

```bash
cd chat_frontend
flutter run -d chrome --dart-define-from-file=env/dev.json
# nhanh gọn: make frontend  (mặc định đã trỏ localhost)
```

**Build PROD (bản Nginx phục vụ):**

```bash
make frontend-build-prod        # build sẵn domain prod + copy vào frontend-dist/
# hoặc thủ công:
cd chat_frontend
flutter build web --release --dart-define-from-file=env/prod.json
# → kết quả ở build/web/ , copy build/web/* vào ../frontend-dist/
```

---

### 5.5. MOBILE — Android

#### A. Chạy DEV trên MÁY ẢO Android (bước từng bước)

**Bước 1 — Chuẩn bị 1 lần:** cài Android Studio → mở **Device Manager** → **Create Device** để tạo một máy ảo (AVD). Kiểm tra toolchain:

```bash
flutter doctor        # dòng "Android toolchain" phải ✓
```

**Bước 2 — Khởi động máy ảo.** Có 2 cách, chọn 1:

```bash
# Cách 1 — bằng Flutter:
flutter emulators                          # liệt kê AVD đã tạo, vd: "Pixel_7_API_34"
flutter emulators --launch Pixel_7_API_34  # thay bằng tên AVD của bạn
```

Hoặc **Cách 2** — mở Android Studio → **Device Manager** → bấm nút ▶ (Play) cạnh máy ảo.

**Bước 3 — Chờ máy ảo boot xong** (thấy màn hình home Android), rồi xác nhận Flutter đã thấy:

```bash
flutter devices        # phải thấy dòng dạng "sdk gphone64 ... • emulator-5554 • android"
```

**Bước 4 — Đảm bảo backend DEV đang chạy** (`make up` + `make backend` ở terminal khác).

**Bước 5 — Chạy app, trỏ về `10.0.2.2` (dùng file `env/dev-android.json`):**

```bash
cd chat_frontend
flutter run --dart-define-from-file=env/dev-android.json
```

> Nếu có nhiều thiết bị, chỉ định rõ: `flutter run -d emulator-5554 --dart-define-from-file=env/dev-android.json`.

#### B. Chạy DEV trên ĐIỆN THOẠI Android THẬT

**Bước 1 — Bật chế độ nhà phát triển trên điện thoại:** Settings → About phone → bấm "Build number" 7 lần → quay lại Settings → **Developer options** → bật **USB debugging**.

**Bước 2 — Cắm cáp USB**, trên điện thoại chọn **Allow** khi hỏi "Allow USB debugging?". Kiểm tra:

```bash
flutter devices        # phải thấy tên điện thoại của bạn
```

**Bước 3 — Lấy IP LAN của máy tính** (điện thoại và máy tính phải cùng WiFi):

```bash
ipconfig getifaddr en0     # macOS (WiFi). Nếu trống thử en1
# Linux: hostname -I | awk '{print $1}'
# Windows: ipconfig  → tìm dòng IPv4 Address
```

Giả sử ra `192.168.0.106`.

**Bước 4 — Chạy app, trỏ về IP đó** (thay IP của bạn vào):

```bash
cd chat_frontend
flutter run \
  --dart-define=API_BASE_URL=http://192.168.0.106:8080 \
  --dart-define=CENTRIFUGO_WS_URL=ws://192.168.0.106:8000/connection/websocket
```

> Nếu không kết nối được: kiểm tra Firewall máy tính cho phép cổng 8080/8000 trong mạng LAN.

#### C. Build PROD Android (bản phát hành)

```bash
cd chat_frontend
# APK — cài trực tiếp / gửi file:
flutter build apk --release --dart-define-from-file=env/prod.json
# → build/app/outputs/flutter-apk/app-release.apk

# AAB — upload Google Play:
flutter build appbundle --release --dart-define-from-file=env/prod.json
# → build/app/outputs/bundle/release/app-release.aab
```

> Cần cấu hình **signing key** trong [chat_frontend/android/](../chat_frontend/android/) để ký bản release. FCM đã có `google-services.json`.

---

### 5.6. MOBILE — iOS (chỉ trên macOS)

#### A. Chạy DEV trên iOS Simulator

**Bước 1 — Mở Simulator:**

```bash
open -a Simulator
```

(Muốn chọn máy cụ thể: Simulator → menu **File → Open Simulator → iPhone 15**...)

**Bước 2 — Xác nhận Flutter thấy simulator:**

```bash
flutter devices        # thấy dòng "iPhone 15 ... • ios • ..."
```

**Bước 3 — Backend DEV đang chạy**, rồi chạy app (iOS Simulator hiểu `localhost` như máy Mac nên dùng `env/dev.json`):

```bash
cd chat_frontend
flutter run -d iphone --dart-define-from-file=env/dev.json
```

#### B. Chạy DEV trên iPhone THẬT

Giống điện thoại Android thật — dùng **IP LAN** (mục 5.5.B), thêm việc mở project trong Xcode (`open ios/Runner.xcworkspace`) để ký **Signing & Capabilities** bằng Apple ID lần đầu:

```bash
cd chat_frontend
flutter run \
  --dart-define=API_BASE_URL=http://192.168.0.106:8080 \
  --dart-define=CENTRIFUGO_WS_URL=ws://192.168.0.106:8000/connection/websocket
```

#### C. Build PROD iOS

```bash
cd chat_frontend
flutter build ipa --release --dart-define-from-file=env/prod.json
```

> Cần Apple Developer account + provisioning profile để archive/upload App Store / TestFlight.

---

### 5.7. DESKTOP (macOS / Windows / Linux)

Desktop chạy cùng máy backend nên dùng `env/dev.json` (localhost).

**Bước 1 — Kích hoạt nền tảng (1 lần) + kiểm tra toolchain:**

```bash
flutter config --enable-macos-desktop      # hoặc --enable-windows-desktop / --enable-linux-desktop
flutter doctor                             # cần Xcode (macOS) / Visual Studio (Windows) / CMake + C++ (Linux)
```

**Bước 2 — Chạy DEV:**

```bash
cd chat_frontend
flutter run -d macos   --dart-define-from-file=env/dev.json
flutter run -d windows --dart-define-from-file=env/dev.json
flutter run -d linux   --dart-define-from-file=env/dev.json
```

**Bước 3 — Build PROD:**

```bash
cd chat_frontend
flutter build macos   --release --dart-define-from-file=env/prod.json
flutter build windows --release --dart-define-from-file=env/prod.json
flutter build linux   --release --dart-define-from-file=env/prod.json
```

> ⚠️ Desktop có nhiều lưu ý riêng (quyền network sandbox trên macOS, local storage Hive, system tray, phím tắt...). Xem chi tiết: [desktop_build_notes.md](../desktop_build_notes.md).

---

## 6. Cập nhật / redeploy production

Khi có thay đổi code:

```bash
git pull

# Nếu đổi frontend:
make frontend-build-prod

# Rebuild + restart (backend build lại nếu code backend đổi):
docker compose -f docker-compose.prod.yml up -d --build
```

Chỉ restart 1 service:

```bash
docker compose -f docker-compose.prod.yml up -d --build backend
docker compose -f docker-compose.prod.yml restart nginx
```

---

## 7. Ngân sách RAM & đĩa

### RAM — mỗi container một hạn mức

`docker-compose.prod.yml` đặt `mem_limit` cho từng service, giá trị đọc từ `.env`.
Không có hạn mức thì JVM đọc RAM **cả máy** và xin tới 70–75%; khi chạm trần, OOM killer
của kernel giết một tiến trình bất kỳ đang xin thêm bộ nhớ — thường không phải thủ phạm,
và Postgres bị giết giữa lúc ghi là kịch bản tệ nhất.

Bảy cấu hình đề xuất (từ 4GB trở lên luôn chừa ≥ 2GB cho hệ điều hành và tiến trình
backup; hồ sơ 2GB là ngoại lệ, xem mục riêng bên dưới):

| Biến | **2GB** | 4GB | 8GB | 13GB | 15GB | 16GB | 32GB |
|---|---|---|---|---|---|---|---|
| `MEM_BACKEND` | 704m | 1280m | 2g | 3072m | 3584m | 4g | 8g |
| `MEM_POSTGRES` | 320m | 768m | 1536m | 2816m | 3584m | 4g | 8g |
| `MEM_LIVEKIT` | 256m | 512m | 1g | 2048m | 2560m | 3g | 6g |
| `MEM_MINIO` | 160m | 256m | 512m | 640m | 768m | 1g | 2g |
| `MEM_CENTRIFUGO` | 96m | 192m | 384m | 640m | 768m | 1g | 2g |
| `MEM_REDIS` | 64m | 128m | 256m | 384m | 512m | 768m | 1g |
| `MEM_NGINX` | 48m | 64m | 128m | 160m | 192m | 256m | 512m |
| `REDIS_MAXMEMORY` | 32mb | 64mb | 128mb | 192mb | 256mb | 384mb | 768mb |
| `REDIS_PUBSUB_HARD` | 4mb | 8mb | 16mb | 24mb | 32mb | 48mb | 64mb |
| `REDIS_PUBSUB_SOFT` | 1mb | 2mb | 4mb | 6mb | 8mb | 12mb | 16mb |
| `PG_SHARED_BUFFERS` | 80MB | 192MB | 384MB | 704MB | 896MB | 1GB | 2GB |
| *Ngưỡng `MemTotal`* | *< 3500* | *≥ 3500* | *≥ 7000* | *≥ 12000* | *≥ 14000* | *≥ 16000* | *≥ 30000* |

Hồ sơ **13GB** phục vụ khoảng `MemTotal` 12000–13999 MB, thêm vào vì cùng một lý do với
hồ sơ 15GB: bậc kế dưới là 7000, nên một máy 13Gi (báo `MemTotal` ~12.7GB) nhận hồ sơ
8GB và bỏ không hơn 6GB. Không kéo dài hồ sơ 15GB xuống đây được — tổng trần 11968MB của
nó đặt trên máy báo 12000MB thì chừa chưa tới 100MB cho hệ điều hành. Tổng ở bậc này là
9760MB: chừa 2.2GB ở biên dưới, ~3.1GB trên máy 13Gi thật.

Hồ sơ **15GB** phục vụ khoảng `MemTotal` 14000–15999 MB. Khoảng này trước đây rơi thẳng
xuống hồ sơ 8GB và bỏ không gần nửa máy — đáng chú ý vì máy 15Gi thường báo `MemTotal`
khoảng 14.x GB. Hồ sơ 16GB không dùng được ở đây: tổng trần của nó là 14336MB, đặt trên
máy báo 15xxx MB thì chừa chưa tới 1GB cho hệ điều hành và backup. Cũng vì vậy ngưỡng
của hồ sơ 16GB được nâng 15000 → 16000, nên **máy 16GB vật lý (báo ~15.9GB) nay nhận hồ
sơ 15GB** — bảo thủ hơn trước, nhưng đúng với quy tắc chừa ≥ 2GB.

Đi kèm mỗi hồ sơ RAM là một ngân sách **tải nghiệp vụ** (`print_workload_budget`) —
pool DB, thread push và trần upload. Hai bên phải khớp nhau: pool 30 kết nối trên một
Postgres 320m, hay trần upload 200MB trên một heap 450MB, đều dẫn thẳng tới OOM.

| Biến | **2GB** | 4GB | 8GB | 13GB | 15GB+ |
|---|---|---|---|---|---|
| `JVM_MAX_RAM_PERCENT` | 65 | 68 | 70 | 70 | 70 |
| `APP_DB_POOL_MAX` | 8 | 12 | 20 | 25 | 30 |
| `PG_MAX_CONNECTIONS` | 25 | 40 | 60 | 80 | 100 |
| `APP_STORAGE_MAX_VIDEO_MB` | 25 | 50 | 100 | 100 | 100 |
| `APP_STORAGE_MAX_FILE_MB` | 25 | 50 | 150 | 200 | 200 |

Hồ sơ 15GB dùng chung ngân sách tải với 16GB: heap ~2.5GB (3584m × 70%) thừa sức cho
tệp 200MB, và 100 connection trên một Postgres 3584m vẫn còn dư sau `shared_buffers`.

Hồ sơ 13GB giữ trần upload 200MB — heap ~2.1GB (3072m × 70%) nuốt một tệp 200MB (bytes
gốc cộng bản sao lúc đẩy lên MinIO ≈ 400MB) mà vẫn còn 80% chỗ — nhưng hạ pool và
`max_connections` một bậc vì Postgres ở đây chỉ 2816m.

Bảng số nằm ở [scripts/resource-profile.sh](../scripts/resource-profile.sh), dùng chung
cho cả lúc đóng gói lẫn lúc cài — một nguồn duy nhất để hai bên không lệch nhau.

Bộ cài on-premise tự đọc RAM và số nhân CPU lúc chạy `install.sh` rồi ghi cấu hình phù
hợp vào `.env`. Biết trước máy đích thì chốt sẵn ngay khi đóng gói:

```bash
./scripts/package-on-premise.sh --domain chat.congtyabc.vn --target-ram 16 --target-cpu 8
```

Máy đích 2GB/2 nhân:

```bash
./scripts/package-on-premise.sh --domain chat.congtyabc.vn --customer "CongTyABC" --target-ram 2 --target-cpu 2 --max-users 20
```

Bộ cài chốt sẵn mang `RESOURCE_PROFILE_LOCKED=1` nên `install.sh` giữ nguyên, không tự
dò nữa — trừ khi máy thật **nhỏ hơn** cấu hình đã chốt: lúc đó hàng rào rộng hơn cả RAM
vật lý nên vô tác dụng, `install.sh` cảnh báo rồi tính lại theo máy thật.

Máy **lớn hơn** hồ sơ đã chốt thì script vẫn tôn trọng ý định lúc đóng gói, vì đó là một
lựa chọn hợp lệ: VPS chạy chung nhiều dịch vụ thì cố ý chỉ chia cho app-chat một phần.
Nhưng nó cũng là cách một bộ cài đóng nhầm máy đích sống sót âm thầm qua mọi lần cài lại,
nên khi máy thật to **gấp đôi trở lên** so với hồ sơ chốt (lệch trọn ít nhất một bậc),
`install.sh` in cảnh báo thay vì im lặng. Muốn dùng hết máy thì cài lại với:

```bash
RECOMPUTE_RESOURCES=1 ./install.sh
```

Cờ này bỏ dòng `LOCKED` rồi tính lại toàn bộ ngân sách theo máy thật — nên dùng thay cho
việc sửa tay từng biến, vì các nhóm phải khớp nhau (`MEM_POSTGRES` đi kèm `PG_*`,
`MEM_BACKEND` đi kèm `APP_STORAGE_MAX_*` và `APP_DB_POOL_*`). Trên VPS tự quản không
dùng bộ cài đóng gói, sửa trực tiếp `.env` rồi `docker compose up -d`.

`install.sh` cũng kiểm tra dung lượng trống trước khi làm bất cứ việc gì: dưới 25GB thì
dừng hẳn (không đủ nạp image), dưới 100GB thì cảnh báo kèm gợi ý hạ giới hạn tệp.

> ⚠️ Đặt quá thấp còn tệ hơn không đặt: mọi service đều `restart: always`, nên container
> bị OOM-kill sẽ khởi động lại vô hạn — hệ thống chập chờn thay vì chết hẳn, khó chẩn
> đoán hơn nhiều. Đo bằng `docker stats --no-stream` lúc tải thật trước khi siết xuống.

### Stack quan sát đã được gỡ bỏ

Prometheus, Grafana và ba exporter (`node`, `postgres`, `redis`) từng chạy mặc định,
chiếm **832MB trần RAM** — trên máy 2GB, nhiều hơn cả Postgres + MinIO + Centrifugo gộp
lại, để phục vụ thứ không tham gia vào việc chạy hệ thống. Đã gỡ khỏi
`docker-compose.prod.yml` cùng hai volume `prometheus_prod_data` / `grafana_prod_data`
và thư mục cấu hình `prometheus/`, `grafana/`.

Còn lại cho chẩn đoán:

| Công cụ | Dùng khi |
|---|---|
| `sudo ./scripts/health-summary.sh` | **Bắt đầu từ đây.** Một màn hình: dịch vụ, đĩa/RAM/CPU, sao lưu, chứng chỉ, license — kèm kết luận. Cron gửi bản này qua email / webhook 07:45 mỗi sáng |
| `docker stats --no-stream` | Xem RAM/CPU thực tế từng container, trước khi siết hạn mức |
| `docker compose logs -f backend` | Lỗi ứng dụng, license, migration |
| `curl 127.0.0.1:8081/actuator/health` | Backend còn phục vụ được không |
| `curl 127.0.0.1:8081/actuator/prometheus` | Metrics thô khi cần đào sâu |

Cổng quản trị 8081 chỉ nghe trên loopback nên không lộ ra Internet. Muốn dựng lại
Grafana sau này thì khôi phục từ Git — commit gỡ bỏ giữ nguyên cấu hình cũ.

Báo động khi dịch vụ sập thì không cần tới stack đó: `scripts/check-uptime.sh` chạy cron
mỗi phút, thử `/actuator/health` trên cổng quản trị, thử `/api/health` đi qua nginx
(đường người dùng thật sự đi, kèm trạng thái Centrifugo), và so số lần tự khởi động lại
của từng container với phút trước (kèm lý do nếu là hết bộ nhớ). Một đợt hỏng tích đủ 3
lần hỏng thì gửi cảnh báo qua email / webhook (`scripts/send-alert.sh`); đợt chỉ khép khi
đã ổn 5 phút liền nên dịch vụ chập chờn vẫn bị báo. Nhắc lại mỗi 30 phút, báo khi khôi
phục; nhật ký ở `/var/log/chat-uptime.log`. Lịch do `setup-backup.sh` đặt. Hai điều nó
**không** làm:

- Không lưu số đo theo thời gian — cần biểu đồ để tra hiệu năng thì vẫn phải dựng lại
  Prometheus/Grafana.
- Không thấy được chính cái máy nó chạy trên đó chết (mất nguồn, mất mạng). Phủ trường
  hợp đó bằng UptimeRobot gọi vào `https://<domain>/api/health` và heartbeat
  `UPTIME_HEARTBEAT_URL` — xem mục "Canh từ bên ngoài" của
  [deploy-runbook-onprem.md](deploy-runbook-onprem.md).

### Hồ sơ 2GB — mức tối thiểu chạy được

Tổng trần của 7 service thường trực là **1648MB**, cộng hai container chạy một lần lúc
`up` (`minio-init`, `sticker-seed`) thì đỉnh khởi động chạm **1792MB**. Trên máy 2GB
thật (~1990MB khả dụng) biên còn lại chỉ khoảng 200MB, nên hồ sơ này đi kèm ba điều
kiện mà `install.sh` tự lo:

1. **Swap 2GB bắt buộc** (`/swapfile`, `vm.swappiness=10`). Mức dùng ổn định chỉ khoảng
   1.1GB — vấn đề là các *đợt ngắn*: JVM lúc khởi động, Postgres lúc VACUUM. Không có
   swap thì mỗi đợt như vậy là một lần OOM killer chọn ngẫu nhiên tiến trình để giết.
   Bỏ qua bằng `SKIP_SWAP_SETUP=1` nếu quản trị viên tự lo swap.
2. **Khởi động hai đợt** — hạ tầng (postgres/redis/minio) chờ healthy rồi mới tới ứng
   dụng, để đỉnh của JVM không chồng lên lúc Postgres khởi tạo cluster.
3. **Trần upload 25MB**. Đây là ràng buộc cứng chứ không phải chính sách:
   [`AttachmentService.upload()`](../chat-backend/src/main/java/com/example/chat/chat/attachment/AttachmentService.java)
   gọi `file.getBytes()` nên cả tệp nằm trong heap một lúc. Heap ở hồ sơ này chỉ ~450MB.

Phù hợp cho **dưới ~20 người dùng**, gọi 1:1. Gọi video nhóm 3 người trở lên sẽ giật vì
2 nhân CPU phải chia cho cả backend lẫn LiveKit. Muốn chạy thật thoải mái thì 8GB/4 nhân.

Kiểm tra sau vài ngày chạy xem có ai bị hệ điều hành giết không:

```bash
for c in backend postgres livekit minio centrifugo; do docker inspect app_chat_${c}_prod --format "$c {{.State.OOMKilled}} restarts={{.RestartCount}}"; done
```

Riêng Redis, con số cần theo dõi là số key bị đuổi — `0` sau vài tuần nghĩa là trần đang
thừa, tăng đều nghĩa là đã chật và client đang phải tải lại lịch sử liên tục:

```bash
docker exec app_chat_redis_prod redis-cli -a "$REDIS_PASSWORD" --no-auth-warning info stats | grep evicted_keys
```

Các điều chỉnh đi kèm hạn mức:

- **Redis** chạy `--maxmemory` + `--maxmemory-policy allkeys-lru`. Dữ liệu trong Redis là
  tạm (history 100 tin/kênh TTL 24h + presence của Centrifugo), nguồn thật là Postgres —
  mất history chỉ khiến client tải lại lịch sử qua API, rẻ hơn OOM rất nhiều. Nhưng đừng
  đặt sát: LRU chỉ đuổi key khi chạm trần, tức đúng lúc cao điểm, và mỗi kênh bị đuổi làm
  toàn bộ client của kênh đó nhận `recovered=false` rồi đồng loạt gọi API lịch sử. Ước
  lượng: một kênh bận (đủ 100 tin) chiếm ~60–120KB, nên 256mb đủ cho ~2000–3500 kênh hoạt
  động trong cửa sổ 24h. Kiểm bằng `evicted_keys` (xem dưới), đừng đoán.
- **Redis không lưu đĩa** (`--save "" --appendonly no`, không mount volume). Snapshot RDB
  chẳng bảo vệ được gì ở đây vì dữ liệu tái tạo được, trong khi lúc `fork` copy-on-write
  nó đội bộ nhớ cgroup lên gần gấp đôi — chính đó mới là đường dẫn tới OOM-kill mà
  `mem_limit` không đỡ được.
- **`REDIS_PUBSUB_HARD` / `SOFT`** giới hạn buffer Redis giữ cho mỗi subscriber. Buffer này
  KHÔNG tính vào `maxmemory` nên là phần bộ nhớ duy nhất vượt được `mem_limit`; mặc định
  32mb của Redis bằng nửa `MEM_REDIS` ở hồ sơ 2GB. Chạm trần thì Centrifugo bị ngắt khỏi
  Redis rồi kết nối lại — client mất recovery một nhịp, thay vì cả Redis bị OOM-kill.
- **Postgres** chạy với `shared_buffers` / `effective_cache_size` / `work_mem` theo hạn
  mức của chính nó, thay cho cấu hình mặc định 128MB. Lưu ý `work_mem` áp dụng cho *mỗi*
  thao tác sắp xếp: mức xấu nhất là `work_mem × PG_MAX_CONNECTIONS`.

### CPU — trần theo nhân

`cpus` đặt trần số nhân mỗi container được dùng. Khác RAM ở một điểm quan trọng: **tổng
trần CPU được phép vượt số nhân thật của máy**. CPU chia theo thời gian, service đang rảnh
nhường ngay cho service bận — đặt trần sát số nhân chỉ làm phí công suất lúc cao điểm.
Cấp chồng lấn RAM thì ngược lại, dẫn thẳng tới OOM.

Tỉ lệ `install.sh` áp theo số nhân máy chủ (`nproc`). Máy **≤ 2 nhân dùng tỉ lệ rộng
hơn**, không hẹp hơn: 40% của 2 nhân cho LiveKit là đúng 0.8 nhân — thấp hơn mức một
cuộc gọi video 3 người cần — và trần cứng thì service không mượn thêm được kể cả khi
cả máy đang rảnh.

| Service | Tỉ lệ (≥3 nhân) | Tỉ lệ (≤2 nhân) | Máy 2 nhân | Máy 4 nhân | Máy 8 nhân |
|---|---|---|---|---|---|
| backend | 40% | 60% | 1.2 | 1.6 | 3.2 |
| livekit | 40% | 75% | 1.5 | 1.6 | 3.2 |
| postgres | 25% | 40% | 0.8 | 1.0 | 2.0 |
| minio | 15% | 25% | 0.5 | 0.6 | 1.2 |
| centrifugo | 15% | 25% | 0.5 | 0.6 | 1.2 |
| redis | 10% | 15% | 0.3 | 0.4 | 0.8 |
| nginx | 10% | 15% | 0.3 | 0.4 | 0.8 |

Trần mỗi container vẫn bị chặn ở số nhân thật — vượt là Docker từ chối tạo container
("range of CPUs is from 0.01 to 2.00") và cả stack chết ngay từ dòng lệnh.

Backend và LiveKit được phần lớn nhất vì đó là hai chỗ CPU thật sự cháy: backend lo fan-out
push và xử lý tệp, LiveKit mã hoá/giải mã SRTP cho từng luồng media. Dưới 4 nhân thì hai
cuộc gọi nhóm cùng lúc đã đủ làm LiveKit nghẽn.

### Đĩa — hai đường dẫn tới "hết dung lượng"

**Log Docker** mặc định không có trần. Compose đã đặt `max-size: 50m`, `max-file: 3` cho
mọi service, giữ tổng log dưới ~1GB cho toàn stack.

**Dữ liệu** nằm trong Docker volume, phần lớn là file đính kèm chứ không phải tin nhắn.
Ước tính cho ~200 người dùng thường xuyên:

| Khoản | Giả định | Một năm |
|---|---|---|
| Tin nhắn (Postgres) | 200 người × 100 tin/ngày, ~1KB kèm index | ~10–15 GB |
| File & ảnh (MinIO) | 200 người × 3 tệp/ngày × 2MB | ~150 GB |
| Kho cá nhân (Feature 031) | trần `APP_MY_DOCUMENTS_QUOTA_MB` × số người | ≤ 1 TB ⚠️ |
| Log (đã giới hạn) | | ~1 GB |

Tức khoảng **200 GB/năm** cho ba khoản đầu; đề xuất 500GB SSD để chứa 2 năm dữ liệu cộng
backup. Khoản file lệch mạnh theo thói quen: một nhóm hay gửi video 100MB tiêu đĩa nhanh
gấp 3–5 lần.

> ⚠️ **Hạn mức kho cá nhân mặc định 5120MB (5GB) là trần MỖI NGƯỜI.** Với 200 người đó là
> 1TB trần lý thuyết — vượt xa mọi cấu hình đĩa ở trên. Mặc định này hợp với triển khai
> **ít người, đĩa rộng**; từ vài chục người trở lên phải hạ `APP_MY_DOCUMENTS_QUOTA_MB`
> cho khớp đĩa thực tế (xem bảng van điều chỉnh bên dưới). Lưu ý thêm: hạn mức càng cao
> thì cơ chế tự dọn càng ít khi kích hoạt — nội dung chỉ tự xoá sau 30 ngày khi người
> dùng đã **vượt** trần, nên trần cao đồng nghĩa dung lượng chỉ tăng một chiều.

Giới hạn kích thước tệp điều chỉnh qua `.env`: `APP_STORAGE_MAX_IMAGE_MB` (20),
`APP_STORAGE_MAX_VIDEO_MB` (100), `APP_STORAGE_MAX_FILE_MB` (200) — hạ xuống là cách
trực tiếp nhất để kìm tốc độ đầy đĩa.

### Kịch bản chuẩn: máy 16GB RAM / 200GB đĩa / ~200 người dùng

Đây là cấu hình triển khai tham chiếu. RAM và CPU theo bảng trên — lưu ý máy 16GB vật lý
thường báo `MemTotal` ~15.9GB nên thực tế nhận **cột 15GB**, không phải 16GB; kiểm bằng
`grep RESOURCE_PROFILE .env` sau khi cài. Riêng đĩa 200GB là **chật hơn mức thoải mái**,
nên cần chia trước và có van điều chỉnh.

| Khoản | Cấp | Ghi chú |
|---|---|---|
| Hệ điều hành + Docker images | 25 GB | 7 image, riêng backend ~400MB |
| Postgres (`pg_prod_data`) | 40 GB | ~15GB/năm với 200 người |
| MinIO (`minio_prod_data`) | 100 GB | File đính kèm + avatar — khoản lớn nhất |
| Log (đã chặn trần) | 1 GB | `max-size 50m × 3` mỗi service |
| Backup tại chỗ | 20 GB | Chỉ giữ bản gần nhất; xem cảnh báo dưới |
| Dự phòng | 14 GB | Đừng để đĩa vượt 85% |

Với 100GB cho MinIO, mức tiêu thụ ~12GB/tháng (ước tính 3 tệp/người/ngày, 2MB/tệp) sẽ
lấp đầy sau khoảng **8 tháng**. Ba van điều chỉnh, dùng khi cần kéo dài:

| Van | Từ | Xuống | Hiệu quả |
|---|---|---|---|
| `APP_STORAGE_MAX_VIDEO_MB` | 100 | 50 | Cắt phần đuôi tốn đĩa nhất |
| `APP_STORAGE_MAX_FILE_MB` | 200 | 100 | Ít ảnh hưởng công việc thường ngày |
| `APP_MY_DOCUMENTS_QUOTA_MB` | 5120 | 100 | Trần kho cá nhân: 1TB → 20GB (bắt buộc hạ ở quy mô 200 người) |

> ⚠️ **Backup phải đẩy ra khỏi máy này.** 200GB không đủ chỗ giữ nhiều bản sao, và dump
> nằm cùng ổ với dữ liệu thì hỏng ổ là mất cả hai. Đặt `BACKUP_RETENTION_DAYS` thấp
> (2–3 ngày) rồi đồng bộ sang NAS hoặc máy khác — xem [scripts/backup-prod.sh](../scripts/backup-prod.sh).

Theo dõi hằng tháng, hành động khi đĩa chạm 70%:

```bash
df -h / && docker system df && docker exec app_chat_postgres_prod psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "\l+"
```

### Postgres — bảo trì nền, hay vì sao "app chậm dần" không hiện trong log

Kiểu hỏng này khác mọi thứ ở trên: **không có lỗi nào cả**. Truy vấn vẫn trả đúng kết quả,
chỉ chậm dần đều qua vài tháng, nên nó không vào log lỗi và không bật báo động nào.

Cơ chế: Postgres không xoá tại chỗ. Mỗi `UPDATE` và `DELETE` để lại một phiên bản chết,
và autovacuum là thứ duy nhất dọn chúng. Nhịp dọn mặc định được đặt rất dè dặt — chỉ khởi
động khi dòng chết đạt **20%** số dòng sống, với tốc độ tương đương vài MB/s. Ở stack này
có hai chỗ nhịp đó không phù hợp:

- **Bảng hàng đợi** (`outbox_events`, `background_tasks`): số dòng sống luôn gần 0 vì job
  GC dọn sạch mỗi đêm, nên ngưỡng theo tỉ lệ mất ý nghĩa. Mỗi dòng lại sinh ít nhất hai
  phiên bản chết (INSERT → UPDATE trạng thái → DELETE).
- **Bảng nhỏ bị UPDATE dày**: `conversations` đổi mỗi tin nhắn, `conversation_members` đổi
  mỗi lần đọc, `device_tokens` đổi mỗi lần mở app.

Ba lớp cấu hình đã xử lý việc này, cần biết cả ba vì chúng ở ba nơi khác nhau:

| Lớp | Ở đâu | Làm gì |
|---|---|---|
| Toàn cục | `.env` → `PG_AUTOVACUUM_COST_LIMIT`, `PG_AUTOVACUUM_MAX_WORKERS`, `PG_GIN_PENDING_LIST_LIMIT` | Nâng tốc độ dọn nền (mặc định Postgres chậm gấp 5–10 lần) |
| Từng bảng | migration `V60__autovacuum_tuning_hot_tables.sql` | Ngưỡng riêng cho bảng hàng đợi và bảng UPDATE dày |
| Phân vùng mới | `MessagePartitionScheduler` | Phân vùng tháng mới không kế thừa gì từ bảng cha — job phải tự áp lại và `ANALYZE` ngay |

Theo dõi bằng cron, cùng nhóm với `check-disk-space.sh`:

```bash
cd /opt/app-chat && ./scripts/pg-health.sh -v
```

Script im lặng khi mọi thứ bình thường và chỉ nói khi có chuyện — dòng chết vượt ngưỡng,
tuổi transaction ID sắp chạm mốc tự dọn, hoặc **có transaction bị bỏ quên đang chặn
vacuum**. Mục cuối là mục quan trọng nhất: một phiên `psql` quên đóng hay một replication
slot chết giữ nguyên mốc dọn, và khi đó mọi tuning ở bảng trên đều vô nghĩa — autovacuum
vẫn chạy, vẫn báo thành công, mà không dọn được gì. Gỡ nó trước, rồi mới tính chuyện khác.

Hai điều **chưa** xử lý, ghi ở đây để người sau không tưởng đã xong:

- **Không có cơ chế gỡ phân vùng cũ.** Số phân vùng của `messages` chỉ tăng, mỗi phân vùng
  mang 9 index. Đây là lựa chọn có chủ ý — người dùng vẫn cuộn được lịch sử cũ — nhưng nó
  có giá, và `pg-health.sh` in ra số phân vùng để theo dõi giá đó.
- **Truy vấn lịch sử không chặn khoảng thời gian dưới**, nên Postgres không cắt bớt được
  phân vùng nào: mở một hội thoại phải chạm index của mọi phân vùng. Chi phí tăng tuyến
  tính theo số tháng vận hành. Sửa được, nhưng phải đổi hợp đồng phân trang nên để riêng.

---

## 8. Sao lưu & dữ liệu

Dữ liệu prod nằm trong Docker named volumes (không mất khi `down`, chỉ mất khi `down -v`):

| Volume | Nội dung |
|--------|----------|
| `pg_prod_data` | Database Postgres |
| `minio_prod_data` | File đính kèm & avatar (MinIO) |

Redis **không** có volume: đã tắt RDB/AOF nên không có gì để lưu. Bản cài trước đây còn
`redis_prod_data` nằm lại trên đĩa, xoá tay được bằng `docker volume rm app-chat_redis_prod_data`.

Backup nhanh Postgres:

```bash
docker exec app_chat_postgres_prod pg_dump -U "$POSTGRES_USER" "$POSTGRES_DB" > backup_$(date +%F).sql
```

> ⚠️ **Không dùng `docker compose down -v` trên prod** — cờ `-v` xóa toàn bộ volume (mất dữ liệu).

---

## 9. Troubleshooting

| Triệu chứng | Nguyên nhân & cách xử lý |
|-------------|--------------------------|
| Backend báo `Connection refused: localhost:8000` | Centrifugo chưa chạy / sai cổng. Kiểm tra `make up` (dev) hoặc service `centrifugo` (prod). |
| JWT bị Centrifugo reject | `CENTRIFUGO_HMAC_SECRET` giữa backend và Centrifugo không khớp. |
| CORS error trên web | Thêm origin frontend vào `APP_CORS_ALLOWED_ORIGINS` (prod) hoặc `client.allowed_origins` trong `centrifugo-config/config.json`. |
| Ảnh/file không tải được trên mobile | Kiểm tra `APP_STORAGE_PUBLIC_BASE_URL` / `APP_AVATAR_PUBLIC_BASE_URL` trỏ đúng domain public. Dev dùng `Env.fixLocalhost` tự đổi `localhost` → host API. |
| WebSocket không kết nối qua Nginx | Đảm bảo block `/connection/websocket` có header `Upgrade`/`Connection "upgrade"` (đã có sẵn trong `nginx.conf`). |
| SSL lỗi chứng chỉ | Kiểm tra volume `/etc/letsencrypt` được mount và đường dẫn `ssl_certificate` trong `nginx.conf` khớp domain. |
| Upload file lớn bị 413 | Tăng `client_max_body_size` trong `nginx.conf` và `APP_MULTIPART_MAX_*` trong `.env`. |

---

## 10. Đóng gói bản on-premise giao khách (một file `.run`)

> Quy trình đầy đủ từng bước — chuẩn bị license, đóng gói, copy lên VPS, cài đặt, xử lý
> sự cố: [deploy-runbook-onprem.md](deploy-runbook-onprem.md). Mục dưới đây là bản tóm tắt.

Khi giao hệ thống cho khách tự chạy trên máy chủ của họ, không dùng quy trình mục 4 mà
đóng gói offline thành **một file tự cài**:

```bash
./scripts/package-on-premise.sh --domain chat.congtyabc.vn --customer "CongTyABC" --days 30
```

Máy build cần Docker + Flutter + JDK 17 + Maven và Internet (để `docker pull` image nền).
Kết quả: `dist/app-chat-CongTyABC-<ngày>.run` chứa toàn bộ image Docker, frontend đã build
theo domain khách, cấu hình, `license.key` và script cài.

Trên máy chủ khách (Linux + Docker Compose v2, mở cổng 80/443 + 7881/tcp, 7882/udp,
3478/udp):

```bash
sudo ./app-chat-CongTyABC-<ngày>.run
```

Mặc định cài vào `/opt/app-chat`; truyền thư mục khác làm tham số nếu cần.

`install.sh` chạy tự động và làm 6 việc: kiểm tra Docker + dung lượng đĩa, sinh `.env`
với toàn bộ secret ngẫu nhiên (gồm mật khẩu `admin` — **in ra màn hình một lần duy nhất**),
chọn ngân sách RAM/CPU theo máy, tạo chứng chỉ tự ký nếu chưa có SSL, `docker load` mọi
image offline, rồi `docker compose up -d`.

Sáu secret bắt buộc phải có giá trị thật, nếu không `SecretsGuard` chặn backend khởi động
ở profile prod: `APP_JWT_SECRET`, `CENTRIFUGO_HMAC_SECRET`, `CENTRIFUGO_API_KEY`,
`LIVEKIT_API_SECRET`, `APP_ADMIN_PASSWORD`, `APP_AUTH_REGISTRATION_SECRET` — `install.sh`
sinh đủ cả sáu.

Sau khi cài: cấp chứng chỉ thật (`certbot`), đăng nhập bằng `admin` + mật khẩu vừa in để
tạo tài khoản nhân viên, đặt cron backup. Chi tiết cơ chế bản quyền và gia hạn:
[on-premise-license.md](on-premise-license.md).

---

## 11. Tham chiếu

- [setup.md](setup.md) — chi tiết cài đặt local
- [architecture.md](architecture.md) — sơ đồ thành phần, ADR
- [centrifugo-integration.md](centrifugo-integration.md) — JWT, kênh, namespace
- [../desktop_build_notes.md](../desktop_build_notes.md) — lưu ý build app desktop (macOS/Windows/Linux)
- [api.md](api.md) — danh sách endpoint & quy ước lỗi
- [.env.example](../.env.example) / [.env.prod.example](../.env.prod.example) — mẫu biến môi trường
