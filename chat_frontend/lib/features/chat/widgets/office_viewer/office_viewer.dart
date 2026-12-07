// Feature 020 — Điểm vào đa nền tảng cho xem nhanh tài liệu Office qua Office
// Online viewer. Web (`dart.library.html`) dùng iframe; native (mobile) dùng
// webview in-app, desktop mở trình duyệt ngoài.
export 'office_viewer_io.dart' if (dart.library.html) 'office_viewer_web.dart';
