// Entry point cho dịch vụ thông báo đa nền tảng.
// Trên web (`dart.library.html`), sử dụng HTML5 Audio và Notification API.
// Trên native (`dart.library.io`), dùng các stub rỗng để tránh lỗi biên dịch.
export 'notification_service_io.dart'
    if (dart.library.html) 'notification_service_web.dart';
