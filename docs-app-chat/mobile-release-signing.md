# Ký bản phát hành Android

Hướng dẫn tạo và dùng "con dấu" (keystore) để phát hành app Android cho người dùng thật.

## Vì sao bắt buộc

Android chỉ cho phép cập nhật đè khi bản mới được ký **cùng một khoá** với bản đang cài trên máy. Chữ ký khác → hệ thống coi là app lạ và từ chối cài (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`, người dùng thấy "Ứng dụng chưa được cài đặt").

Mặc định của Flutter là ký bản release bằng **debug keystore** (`~/.android/debug.keystore`). File đó do máy tự sinh, mỗi máy một khác và không nằm trong repo. Hệ quả nếu cứ dùng:

- Đổi máy build / cài lại hệ điều hành → chữ ký mới → người dùng **không cập nhật được**, phải gỡ app và mất toàn bộ dữ liệu cục bộ.
- Mất file debug.keystore → mất luôn khả năng cập nhật, không tạo lại được cái giống hệt.
- Không đưa lên Google Play được.

## Tạo keystore (làm MỘT lần, giữ mãi)

Đặt file ngoài repo để không lỡ tay commit:

```bash
mkdir -p ~/keys && keytool -genkey -v -keystore ~/keys/novachat-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias novachat
```

`keytool` đi kèm JDK (đã có sẵn vì backend dùng Java 17). Lệnh sẽ hỏi:

| Câu hỏi | Điền gì |
|---|---|
| Enter keystore password | Mật khẩu tự đặt — **ghi lại ngay**, mất là mất vĩnh viễn |
| Re-enter new password | Nhập lại |
| What is your first and last name? | Tên bạn hoặc tên công ty |
| Organizational unit / Organization | Tên bộ phận / công ty (để trống cũng được, Enter) |
| City / State / Country code | Ví dụ `Hanoi` / `Hanoi` / `VN` |
| Is CN=... correct? | Gõ `yes` |

`-validity 10000` là ~27 năm; keystore hết hạn thì không phát hành bản cập nhật được nữa, nên để dài.

## Khai báo cho dự án

```bash
cp chat_frontend/android/key.properties.example chat_frontend/android/key.properties
```

Mở `chat_frontend/android/key.properties` và điền 4 dòng: `storeFile` (đường dẫn tuyệt đối tới file `.jks`), `storePassword`, `keyAlias` (`novachat` nếu theo lệnh trên), `keyPassword`.

File này đã nằm trong `.gitignore` cùng `*.jks`/`*.keystore` — **không commit**.

## Build bản phát hành

```bash
cd chat_frontend && flutter build apk --release
```

File ra ở `build/app/outputs/flutter-apk/app-release.apk`.

Thiếu `key.properties` thì build vẫn chạy nhưng lùi về debug key (Gradle ghi cảnh báo `CẢNH BÁO: thiếu android/key.properties`, tuy `flutter build` thường lọc mất dòng này). Bản đó chỉ để thử tại chỗ, **không phát cho người dùng**.

**Luôn kiểm tra chữ ký trước khi phát hành.** Dùng `apksigner` của Android SDK — `keytool -printcert -jarfile` KHÔNG đọc được APK ký theo scheme v2/v3 (nó báo "Not a signed jar file" dù APK đã ký đúng). Lệnh dưới đây dùng đường dẫn tuyệt đối để chạy được từ bất kỳ thư mục nào (đường dẫn tương đối `build/...` chỉ đúng khi đang đứng trong `chat_frontend`):

```bash
~/Library/Android/sdk/build-tools/37.0.0/apksigner verify --print-certs ~/my_projects/app-chat/chat_frontend/build/app/outputs/flutter-apk/app-release.apk
```

Số `37.0.0` là phiên bản build-tools đang cài; xem bản có sẵn bằng `ls ~/Library/Android/sdk/build-tools/`.

Thấy `CN=Android Debug` nghĩa là **vẫn đang ký bằng debug key** — chưa phát hành được. Khi đã cấu hình đúng, dòng `certificate DN` phải khớp thông tin bạn nhập lúc tạo keystore, và `SHA-256 digest` phải trùng với:

```bash
keytool -list -v -keystore ~/keys/novachat-release.jks -alias novachat
```

## Sao lưu — phần quan trọng nhất

Mất keystore = **không bao giờ** cập nhật được app cho người đã cài. Không có cách khôi phục.

- Sao lưu file `.jks` ở ít nhất 2 nơi tách biệt (ổ ngoài + kho mật khẩu của công ty).
- Lưu mật khẩu vào trình quản lý mật khẩu, không để cùng chỗ với file.
- Khi đổi máy: chép file `.jks` sang, tạo lại `key.properties` trỏ đúng đường dẫn mới. Không tạo keystore mới.

## Chuyển từ bản đã phát bằng debug key

Nếu đã lỡ phát APK ký bằng debug key cho người dùng, lần đầu chuyển sang keystore riêng họ sẽ phải **gỡ app rồi cài lại một lần** (mất dữ liệu cục bộ trên máy đó, tài khoản và tin nhắn trên server không ảnh hưởng). Không có cách tránh — đổi chữ ký là đổi chữ ký. Càng chuyển sớm càng ít người bị.
