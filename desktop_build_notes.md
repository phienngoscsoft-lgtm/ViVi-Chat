# Hướng dẫn & Lưu ý khi Build ứng dụng Desktop (Flutter)

Tài liệu này tổng hợp các lưu ý quan trọng cần chuẩn bị và kiểm tra khi chuyển đổi/phát triển ứng dụng chat từ phiên bản Web/Mobile sang các nền tảng Desktop (macOS, Windows, Linux).

---

## 1. Cấu hình môi trường và Toolchain

Để build bản cài đặt cho từng nền tảng, bạn cần thực hiện build trực tiếp trên hệ điều hành đó.

* **Lệnh kích hoạt nền tảng:**
  ```bash
  flutter config --enable-macos-desktop
  flutter config --enable-windows-desktop
  flutter config --enable-linux-desktop
  ```
* **Kiểm tra công cụ build:** Chạy `flutter doctor` để đảm bảo đã cài đầy đủ Xcode (macOS), Visual Studio (Windows), hoặc C++ Compiler & CMake (Linux).

---

## 2. Cấp quyền mạng (Network Sandbox) - Cực kỳ quan trọng trên macOS

Mặc định, hệ điều hành macOS áp dụng cơ chế Sandbox bảo mật rất chặt chẽ, tự động chặn toàn bộ kết nối mạng bên ngoài. Nếu không cấp quyền, app sẽ gặp lỗi `SocketException` khi kết nối API hoặc Centrifugo.

* **Các file cần chỉnh sửa:**
  * `macos/Runner/DebugProfile.entitlements`
  * `macos/Runner/Release.entitlements`
* **Nội dung cần thêm:**
  ```xml
  <key>com.apple.security.network.client</key>
  <true/>
  ```

---

## 3. Lưu trữ cục bộ (Local Storage & Cache)

Ứng dụng đang sử dụng `Hive` để thực hiện lưu tin nhắn và hội thoại ngoại tuyến trong [local_cache_service.dart](file:///Users/phiennv/my_projects/app-chat/chat_frontend/lib/services/local_cache_service.dart).

* **Khởi tạo:** Trong [main.dart](file:///Users/phiennv/my_projects/app-chat/chat_frontend/lib/main.dart), dòng `await Hive.initFlutter()` sẽ tự động tìm và cấp phát đường dẫn thư mục lưu trữ phù hợp của hệ điều hành (thư mục `Application Support` trên macOS hoặc `AppData` trên Windows).
* **Lưu ý:** Đảm bảo thư mục lưu trữ này có quyền ghi (Read/Write permission) và không bị các phần mềm dọn dẹp hệ thống xóa nhầm.

---

## 4. Quản lý cửa sổ (Window Management)

Người dùng Desktop có thể tự do co giãn hoặc thay đổi kích thước cửa sổ ứng dụng. 

* **Giải pháp đề xuất:** Sử dụng package `window_manager` để cấu hình trong [main.dart](file:///Users/phiennv/my_projects/app-chat/chat_frontend/lib/main.dart):
  * Thiết lập kích thước tối thiểu (Minimum Size) - ví dụ: `800x600` để tránh vỡ bố cục giao diện.
  * Cấu hình ghi nhớ kích thước và vị trí cửa sổ ở lần mở gần nhất.
  * Custom Title Bar (nếu muốn làm dạng frameless giống Telegram, Slack).

---

## 5. Tương tác File và Tài liệu (Upload / Download)

* **Tải file lên (Upload):** Ngoài nút chọn file truyền thống, người dùng Desktop có thói quen **Kéo & Thả** tệp tin trực tiếp từ Desktop/Finder vào ô chat. Hãy bổ sung tính năng này bằng package `desktop_drop`.
* **Tải file xuống (Download):** Cần chuyển đổi cơ chế tự động tải của Web sang cơ chế mở hộp thoại chọn thư mục lưu file trên ổ cứng bằng package `file_picker` kết hợp với `path_provider`.

---

## 6. Trải nghiệm người dùng Desktop (UX/UI Desktop)

* **Phím tắt (Keyboard Shortcuts):**
  * Gửi tin nhắn bằng phím `Enter`, xuống dòng bằng `Shift + Enter` (hoặc cấu hình ngược lại theo sở thích người dùng).
  * Tìm kiếm nhanh bằng `Cmd + F` (macOS) hoặc `Ctrl + F` (Windows/Linux).
  * Sử dụng phím `Esc` để đóng nhanh các Popup, Modal, Image Viewer hoặc hủy chế độ soạn thảo (Reply/Edit).
* **Hover & Mouse Cursor:** Kiểm tra hiệu ứng đổi màu nền của các item và thay đổi con trỏ chuột thành `SystemMouseCursors.click` khi di chuột qua các thành phần có thể click.
* **Chuột phải (Context Menu):** Xây dựng menu chuột phải riêng cho tin nhắn (Copy, Delete, Reply) thay vì nhấn giữ.

---

## 7. Chạy ngầm và Thông báo (System Tray & Notifications)

* **Chạy ngầm (System Tray):** Khi nhấn nút `[x]` đóng cửa sổ, app chat không nên tắt hoàn toàn mà nên ẩn xuống khay hệ thống (System Tray trên Windows / Menu Bar trên macOS) để tiếp tục nhận tin nhắn. Sử dụng package `system_tray`.
* **Thông báo hệ thống:** Sử dụng package `flutter_local_notifications` để đẩy thông báo hệ thống lên màn hình khi app đang chạy ngầm hoặc thu nhỏ.
* **Khởi động cùng máy tính:** Hỗ trợ tùy chọn khởi động cùng hệ điều hành bằng package `launch_at_startup`.
