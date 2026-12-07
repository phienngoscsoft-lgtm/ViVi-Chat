/// Đường dẫn asset dùng ở nhiều tầng (services lẫn features).
///
/// Đặt ở `core/` vì cả hai tầng đều cần: `services/call_push_service.dart`
/// truyền tên asset thẳng cho plugin callkit (UI cuộc gọi native trên mobile),
/// còn các widget trong `features/call/` dựng ảnh cho màn hình cuộc gọi trên
/// desktop/web. Để hằng số ở một trong hai tầng sẽ tạo phụ thuộc ngược.
library;

/// Ảnh thay cho avatar khi người dùng chưa đặt ảnh đại diện: hình người vô diện
/// màu xám — quy ước quen thuộc, và không bị đọc nhầm thành logo/thông báo hệ
/// thống như khi dùng icon app.
const String defaultAvatarAsset = 'assets/default_avatar.png';
