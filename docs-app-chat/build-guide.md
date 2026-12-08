# Hướng dẫn build

Muốn build ra thứ gì thì bắt đầu đọc từ tài liệu này: backend, web, Android, iOS, macOS,
Windows, hay bộ cài on-premise. Mỗi mục có lệnh chính và các lỗi hay gặp. Phần ký số /
phát hành dài thì nằm trong tài liệu riêng, có link ở từng mục.

Chạy app ở môi trường dev (hot reload, máy ảo, điện thoại thật) không thuộc phạm vi tài
liệu này. Xem [deployment.md](deployment.md) mục 3 và 5.

---

## Tóm tắt — muốn build gì

| Mục tiêu | Build trên máy | Lệnh chính | Kết quả |
|---|---|---|---|
| Backend (JAR) | Bất kỳ, có JDK 17 | `make backend-build` | `chat-backend/target/chat-backend-0.0.1-SNAPSHOT.jar` |
| Backend (Docker image) | Bất kỳ, có Docker | `docker build -t app-chat-backend:latest ./chat-backend` | image `app-chat-backend:latest` |
| Web | Bất kỳ | `make frontend-build-prod` | `frontend-dist/` |
| Android | Có Android SDK | `flutter build apk --release …` | `app-release.apk` |
| iOS | **macOS** + Xcode | `flutter build ipa --release …` | `build/ios/ipa/*.ipa` |
| macOS | **macOS** + Xcode | `./scripts/release-macos.sh` | `dist/ViViChat-<phiên bản>-<build>.dmg` |
| Windows | **Windows**, hoặc GitHub Actions | workflow *Build Windows Application* | `ViViChat-Setup-1.0.0.exe` |
| Linux | **Linux** | `flutter build linux --release …` | `build/linux/x64/release/bundle/` |
| Bộ cài on-premise | macOS/Linux + Docker | `./scripts/package-on-premise.sh --domain …` | `dist/app-chat-<khách>-<ngày>.run` |

`…` là tham số chọn server, xem [mục 2.1](#21-server-đích--file-env). Bỏ quên tham số này là
lỗi build hay gặp nhất.

---

## 1. Chuẩn bị (làm một lần)

| Công cụ | Phiên bản | Cần cho |
|---|---|---|
| JDK | 17 | Backend, ký Android (`keytool`) |
| Maven | 3.9+ (hoặc `./mvnw`) | Backend |
| Flutter | **3.41.9** (stable) | Mọi bản frontend |
| Docker | Mới nhất | Image backend, bộ cài on-premise, test backend |
| Android Studio / SDK | Mới nhất | Android |
| Xcode | Mới nhất | iOS, macOS |
| Visual Studio 2022 (Desktop C++) | Mới nhất | Windows |

Flutter được ghim đúng **3.41.9**, cùng bản CI dùng. Bản mới hơn siết luật type-promotion,
khiến `livekit_client` và `pdfrx_engine` không biên dịch được nữa.

```bash
cd chat_frontend && flutter pub get && flutter doctor
```

`flutter doctor` phải có dấu ✓ ở toolchain của nền tảng bạn định build.

---

## 2. Ba thứ phải chốt trước mỗi bản build

### 2.1. Server đích — file env

Bản build nào cũng **cứng** địa chỉ backend ngay lúc biên dịch. Địa chỉ đó lấy từ file
trong `chat_frontend/env/`:

| File | Server |
|---|---|
| `env/prod.json` | `chat.sync.greentomatoes.online` |
| `env/dev.json`, `dev-android.json`, `dev-lan.json` | Máy dev, **không** dùng cho bản phát hành |

Mọi lệnh build frontend đều phải kèm:

```bash
--dart-define-from-file=env/<server>.json
```

Quên tham số này thì app lấy giá trị mặc định là `http://localhost:8080` (xem
[lib/core/env.dart](../chat_frontend/lib/core/env.dart)). App vẫn build được, chỉ hỏng khi
khách mở ra: báo lỗi kết nối.

Server mặc định khác nhau tuỳ đường build, nên phải kiểm tra trước:

| Đường build | Server mặc định |
|---|---|
| `make frontend-build-prod` | greentomatoes (cứng trong [Makefile](../Makefile)) |
| Workflow Windows trên GitHub | prod (đổi được qua input `api_base_url`) |
| `dart run msix:create` | prod (`windows_build_args` trong `pubspec.yaml`) |

Có khách mới thì **tạo file env mới**, đừng sửa file của khách cũ.

> Bản release chỉ dùng `API_BASE_URL`. Còn địa chỉ realtime thì do backend trả về cùng
> token, nên `CENTRIFUGO_WS_URL` trong file env chỉ có tác dụng ở bản debug (xem
> [lib/services/centrifugo_ws_url.dart](../chat_frontend/lib/services/centrifugo_ws_url.dart)).

### 2.2. Version

Sửa `version:` trong [chat_frontend/pubspec.yaml](../chat_frontend/pubspec.yaml), ví dụ
`1.0.2+4`: phần trước `+` là version hiển thị, phần sau là build number.

- **iOS**: App Store Connect từ chối build trùng build number, kể cả khi build cũ đã bị xoá.
- **Windows**: version của installer là `AppVersion` trong
  [installer/sync.iss](../chat_frontend/installer/sync.iss), file này **không** đọc theo
  `pubspec.yaml`. MSIX thì dùng `msix_version` (đủ 4 số, ví dụ `1.0.1.0`).

### 2.3. Cờ tính năng

| Cờ | Mặc định | Đổi bằng |
|---|---|---|
| `PERSONAL_STICKERS` (sticker cá nhân, feature 039) | Bật | `--dart-define=PERSONAL_STICKERS=false` để tắt |

> Bản build bật `PERSONAL_STICKERS` cần máy chủ đã có API `/api/stickers/mine` (migration V80).
> Trỏ tới máy chủ chưa triển khai 039 thì build kèm cờ tắt, nếu không mục "Của tôi" sẽ báo lỗi 404.

Dùng được cùng lúc với `--dart-define-from-file`.

---

## 3. Backend

```bash
make backend-test     # chạy test trước (cần `make up` để có Postgres localhost:5432)
make backend-build    # → chat-backend/target/chat-backend-0.0.1-SNAPSHOT.jar
```

Test backend dùng database `chat_test` trong container Postgres dev, **không** dùng
Testcontainers.

**Docker image**: [chat-backend/Dockerfile](../chat-backend/Dockerfile) build theo 2 tầng
(Maven build xong mới chạy trên JRE), nên máy build không cần JDK:

```bash
docker build --platform linux/amd64 -t app-chat-backend:latest ./chat-backend
```

Nếu VPS tự quản lý thì để compose build luôn khi deploy:
`docker compose -f docker-compose.prod.yml up -d --build backend`. Xem
[deployment.md](deployment.md) mục 4 và mục 6.

---

## 4. Web

```bash
make frontend-build-prod
```

Lệnh này build bản release trỏ về greentomatoes, rồi chép `build/web/*` vào `frontend-dist/`.
Nginx phục vụ web từ thư mục đó.

Build cho server khác thì chạy tay:

```bash
cd chat_frontend
flutter build web --release --dart-define-from-file=env/<server>.json
rm -rf ../frontend-dist/* && cp -r build/web/* ../frontend-dist/
```

`frontend-dist/` **có commit vào Git**. Vì vậy trước khi commit, kiểm tra xem bản trong đó
có đúng server không.

---

## 5. Android

**Một lần**: tạo keystore và file `android/key.properties`. Xem
[mobile-release-signing.md](mobile-release-signing.md).

```bash
cd chat_frontend

# APK — gửi file hoặc cài trực tiếp
flutter build apk --release --dart-define-from-file=env/<server>.json
# → build/app/outputs/flutter-apk/app-release.apk

# AAB — đưa lên Google Play (quy trình đầy đủ: google-play-release.md)
flutter build appbundle --release --dart-define-from-file=env/<server>.json
# → build/app/outputs/bundle/release/app-release.aab
```

**Luôn kiểm tra chữ ký trước khi gửi:**

```bash
~/Library/Android/sdk/build-tools/<phiên-bản>/apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
```

Nếu thấy `CN=Android Debug` thì bản này đang ký bằng debug key, vì thiếu `key.properties`.
Không phát bản đó cho người dùng: lần cập nhật sau họ sẽ không cài đè được.

---

## 6. iOS

Cần máy Mac, Xcode, và một **team Apple Developer trả phí**. Nếu chỉ có Apple ID miễn phí
thì chỉ cài được lên máy của chính mình, không đưa lên TestFlight được.

```bash
cd chat_frontend
flutter build ipa --release --dart-define-from-file=env/<server>.json
# → build/ios/ipa/*.ipa   (archive: build/ios/archive/Runner.xcarchive)
```

Có hai cách upload: **Transporter** (kéo file `.ipa` vào), hoặc Xcode → Organizer →
Distribute App.

Trước lần build đầu cần làm mấy việc: gán Team cho **cả 2 target** (`Runner` và
`NotificationServiceExtension`), nạp APNs key vào Firebase, khai export compliance. Xem
[handover-macos-ios.md](handover-macos-ios.md) mục 3. Thiếu APNs key thì app vẫn chạy
bình thường, chỉ là **không bao giờ có thông báo**.

---

## 7. macOS

```bash
cd chat_frontend
flutter build macos --release --dart-define-from-file=env/<server>.json
# → build/macos/Build/Products/Release/ViViChat.app
```

Bản này **chỉ chạy được trên máy build**. Phát hành cho người dùng thì dùng script, nó
build, ký Developer ID, đóng DMG và notarize trong một lượt:

```bash
./scripts/release-macos.sh                  # → dist/ViViChat-<phiên bản>-<build>.dmg
```

Lần đầu cần chứng chỉ `Developer ID Application` và thông tin notarize trên máy build, xem
[handover-macos-ios.md](handover-macos-ios.md) mục 2.1.

Nghiệm thu trên **một máy Mac khác**. Máy build luôn tin app của chính nó, nên không phát
hiện được lỗi ký:

```bash
spctl -a -vvv -t install "/Applications/ViViChat.app"   # phải ra: accepted, Notarized Developer ID
```

---

## 8. Windows

Flutter Windows và Inno Setup **chỉ chạy trên Windows**. Không có máy Windows thì dùng CI.

### Cách khuyên dùng: GitHub Actions

Workflow [build-windows.yml](../.github/workflows/build-windows.yml) làm trọn quy trình:
build release → chép Visual C++ runtime → đóng gói Inno Setup.

Workflow **không tự chạy khi push** — runner Windows tốn phút gấp đôi, nên chỉ build khi
cần: Actions → *Build Windows Application* → **Run workflow**, chọn nhánh.

| Nhánh chọn khi chạy | Lấy file ở đâu |
|---|---|
| Nhánh bất kỳ (không phải `main`) | Artifact `ViViChat-Windows-Installer` của lượt chạy (giữ 7 ngày) |
| `main` | GitHub Release `windows-build-<số run>` (link cố định) |

Server mặc định là **prod**. Build cho server khác thì điền `api_base_url` /
`centrifugo_ws_url` khi bấm chạy.

### Build tay trên máy Windows

```bat
cd chat_frontend
flutter clean && flutter pub get
pwsh ..\.github\scripts\windows-prepare-native-deps.ps1 -FlutterProjectDir .
flutter build windows --release --dart-define-from-file=env/<server>.json
```

Script `windows-prepare-native-deps.ps1` tải sẵn libwebrtc và pdfium, có retry. Bỏ qua
script này thì `flutter build` tự tải giữa chừng, mạng chập một nhịp là đỏ với lỗi mù mờ
`Building native assets failed`.

Kết quả là **cả thư mục** `build\windows\x64\runner\Release\`, không riêng file
`ViViChat.exe`.

**Bắt buộc**: chép Visual C++ runtime vào cạnh exe. Lấy các file `*.dll` trong
`<Visual Studio>\VC\Redist\MSVC\<phiên-bản>\x64\Microsoft.VC*.CRT\` và chép vào thư mục
`Release\`. Ít nhất phải có `MSVCP140.dll` và `VCRUNTIME140.dll`. Thiếu bước này thì máy
nào có `MSVCP140.dll` cũ sẽ trắng màn hình rồi tự tắt sau vài giây, mà log không để lại
dòng nào. CI tự làm bước này, build tay thì phải nhớ.

Sau đó đóng installer: mở `installer\sync.iss` bằng Inno Setup Compiler → **Build**
(`Ctrl+F9`). File ra ở `installer\dist\ViViChat-Setup-<AppVersion>.exe`.

Chi tiết và phương án MSIX:
[installer/README.md](../chat_frontend/installer/README.md),
[installer/README-msix.md](../chat_frontend/installer/README-msix.md).

---

## 9. Linux

```bash
cd chat_frontend
flutter build linux --release --dart-define-from-file=env/<server>.json
# → build/linux/x64/release/bundle/   (giao cả thư mục)
```

Bản Linux chưa có bộ cài đóng gói sẵn.

---

## 10. Bộ cài on-premise (file `.run`)

Bộ cài gom web, backend và mọi Docker image vào **một file**, chạy được trên máy chủ không
có Internet.

```bash
./scripts/package-on-premise.sh --domain chat.congtyabc.vn --customer "CongTyABC" --target-ram 8 --target-cpu 4
```

Trước khi chạy:

- Sinh `license.key` cho khách. Xem [on-premise-license.md](on-premise-license.md).
- Kiểm tra kiến trúc CPU máy chủ khách: `ssh user@vps 'uname -m'`. Script mặc định build
  `linux/amd64`. Nếu máy khách ra `aarch64` thì phải sửa `--platform` trong script trước.
- Máy build là Apple Silicon thì bật Rosetta trong Docker Desktop. Không bật thì riêng bước
  build image có thể mất 15–25 phút.

Script **ghi đè `frontend-dist/`** bằng bản web trỏ domain khách. Đóng gói xong nhớ trả lại
bằng `git checkout frontend-dist/`, nếu không thì lần commit sau sẽ đưa web của khách lên
`main`.

Toàn bộ quy trình đóng gói → copy lên VPS → cài đặt: xem
[deploy-runbook-onprem.md](deploy-runbook-onprem.md).

---

## 11. Checklist trước khi giao bản build

- [ ] Đúng file env của server đích (mục 2.1).
- [ ] Đã tăng version / build number (mục 2.2).
- [ ] Cờ tính năng đúng ý (mục 2.3).
- [ ] `make backend-test` và `make frontend-test` xanh (nếu đụng tới).
- [ ] Android: `apksigner` **không** ra `CN=Android Debug`.
- [ ] macOS: `spctl` ra `accepted` trên một máy Mac khác.
- [ ] Windows: thư mục `Release\` có `MSVCP140.dll` và `VCRUNTIME140.dll`.
- [ ] Mở bản build: đăng nhập, gửi một tin, máy khác nhận được realtime.
- [ ] `git status` không thấy `frontend-dist/` bị đổi ngoài ý muốn.

---

## Lỗi hay gặp

| Triệu chứng | Nguyên nhân | Cách sửa |
|---|---|---|
| App mở ra báo lỗi kết nối, chưa đăng nhập được | Build thiếu `--dart-define-from-file`, app đang trỏ `localhost` | Build lại kèm file env (mục 2.1) |
| Android báo "Ứng dụng chưa được cài đặt" khi cập nhật | Bản mới ký khác khoá với bản cũ | Dùng đúng keystore cũ ([mobile-release-signing.md](mobile-release-signing.md)) |
| Windows trắng màn hình rồi tự tắt, không có log | Thiếu Visual C++ runtime cạnh exe | Chép CRT DLL (mục 8) |
| `Building native assets failed` khi build Windows | Tải libwebrtc/pdfium giữa lúc build bị đứt | Chạy `windows-prepare-native-deps.ps1` trước |
| Lỗi biên dịch trong `livekit_client` / `pdfrx_engine` | Flutter mới hơn 3.41.9 | Về đúng Flutter 3.41.9 |
| Build macOS release đỏ ở `release_unpack_macos`: *does not contain architectures "arm64 x86_64"* | `lipo` của Xcode 27 không nhận `-verify_arch` nhiều kiến trúc, Flutter 3.41.9 lại gọi đúng kiểu đó | Đã vá bằng `macos/xcode27-lipo-shim/`; lỗi quay lại nghĩa là build phase *Flutter Assemble* mất dòng `PATH=` |
| macOS: "Apple không thể kiểm tra app này…" | Chưa ký Developer ID / chưa notarize | [handover-macos-ios.md](handover-macos-ios.md) mục 2 |
| App macOS không gọi được API (`SocketException`) | Thiếu entitlement `com.apple.security.network.client` | Kiểm tra `macos/Runner/*.entitlements` |
| App Store Connect từ chối build | Trùng build number | Tăng phần sau dấu `+` trong `version:` |
| iOS chạy bình thường nhưng không có thông báo | Chưa nạp APNs key vào Firebase | [handover-macos-ios.md](handover-macos-ios.md) mục 3.2 |
| Container backend không khởi động trên VPS khách | Image `amd64` chạy trên máy ARM | Sửa `--platform` rồi đóng gói lại (mục 10) |
