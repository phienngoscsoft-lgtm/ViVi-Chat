# Đóng gói bản Windows của ViVi Chat cho khách dùng thử

Tạo một file cài đặt duy nhất (`ViViChat-Setup-1.0.0.exe`) để khách chạy một lần là cài
vào máy: có shortcut Desktop + Start Menu, gỡ được qua "Add or remove programs".

Backend dùng server đã deploy sẵn (`https://chat.sync.greentomatoes.online`) —
khách **không cần cài gì thêm**, chỉ cần máy có mạng.

---

## Cách khuyên dùng — build qua GitHub Actions (không cần máy Windows)

Repo đã có workflow `.github/workflows/build-windows.yml` tự làm hết:
build Release (trỏ prod) → chạy Inno Setup → xuất `ViViChat-Setup-1.0.0.exe`.

1. Vào GitHub → tab **Actions** → workflow **Build Windows Application**.
2. Bấm **Run workflow** (hoặc push lên nhánh `main`).
3. Chờ chạy xong → tải artifact **`ViViChat-Windows-Installer`** → giải nén ra
   `ViViChat-Setup-1.0.0.exe`. Đây là file gửi cho khách.

Artifact `ViViChat-Windows-Release` (zip) là bản dự phòng để giải nén chạy trực tiếp.

Phần dưới đây chỉ cần khi bạn muốn **build tay trên máy Windows** thay vì CI.

> ⚠️ Các bước build tay dưới đây chạy TRÊN MÁY WINDOWS. Flutter Windows build và
> Inno Setup đều không chạy trên macOS/Linux.

---

## Bước 1 — Build app ở chế độ Release, trỏ đúng backend prod

Trong thư mục `chat_frontend`:

```bat
flutter clean
flutter pub get
flutter build windows --release --dart-define-from-file=env/prod.json
```

> `--dart-define-from-file=env/prod.json` là **bắt buộc** — nếu quên, app sẽ trỏ về
> `localhost:8080` (xem `lib/core/env.dart`) và khách không kết nối được server.

Kết quả nằm ở: `build\windows\x64\runner\Release\` — gồm `ViViChat.exe`, các file `.dll`
và thư mục `data\`. **Cả thư mục này** mới là "app", không phải riêng `ViViChat.exe`.

Kiểm tra thử: mở `ViViChat.exe` trong thư mục đó, đăng nhập được là build OK.

## Bước 2 — Cài Inno Setup (chỉ làm một lần)

Tải và cài từ: https://jrsoftware.org/isdl.php

## Bước 3 — Tạo file cài đặt

- Mở `installer\sync.iss` bằng **Inno Setup Compiler**.
- Bấm **Build** (hoặc `Ctrl+F9`).
- File cài đặt xuất ra: `installer\dist\ViViChat-Setup-1.0.0.exe`.

Gửi đúng file `ViViChat-Setup-1.0.0.exe` này cho khách. Chạy → Next → Install → xong.

---

## Lưu ý khi giao cho khách

- **SmartScreen của Windows** có thể cảnh báo "Unknown publisher" vì installer chưa
  được ký số (code signing). Khách bấm **More info → Run anyway** là cài được. Muốn
  bỏ hẳn cảnh báo thì cần mua chứng chỉ code-signing (chưa cần cho bản dùng thử).
- Muốn **cài chung cho mọi user** vào `C:\Program Files`: mở `sync.iss`, đổi
  `PrivilegesRequired=lowest` → `PrivilegesRequired=admin`. Khi đó khách phải bấm
  "Yes" ở hộp thoại UAC.
- Khi ra bản mới: tăng `version` trong `pubspec.yaml`, đổi `AppVersion` trong
  `sync.iss` cho khớp, rồi lặp lại Bước 1–3. Installer mới sẽ tự cập nhật đè bản cũ.

## Phương án thay thế nhanh (không "cài", chỉ giải nén)

Nếu chỉ cần khách chạy thử nhanh, có thể **nén cả thư mục Release thành `.zip`**,
gửi khách giải nén rồi chạy `ViViChat.exe`. Không có shortcut/uninstaller nhưng khỏi
cần Inno Setup. Cách "cài đặt" ở trên vẫn chuyên nghiệp và gọn cho khách hơn.
