// Entry point cho dịch vụ hình nền chat từ ảnh thiết bị, đa nền tảng.
// Trên native (`dart.library.io`): chọn ảnh từ thư viện, copy vào thư mục
// documents của app và trả về tên file để lưu theo từng hội thoại.
// Trên web: chưa hỗ trợ (không có filesystem bền vững) — các hàm trả no-op.
export 'chat_wallpaper_service_io.dart'
    if (dart.library.html) 'chat_wallpaper_service_web.dart';
