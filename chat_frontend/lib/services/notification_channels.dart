/// Id kênh thông báo Android.
///
/// Tách khỏi `notification_service_io.dart` vì đây chỉ là **hằng chuỗi**, không
/// phải API riêng của nền tảng nào: bản web của service không định nghĩa chúng,
/// nên mọi file dùng chung facade `notification_service.dart` sẽ không biên dịch
/// được khi build web. Đặt ở file trung lập để cả hai phía import thẳng.
library;

/// Kênh tin nhắn mặc định. Phải trùng với:
/// - `default_notification_channel_id` trong AndroidManifest.xml
/// - `channel_id` mà backend gửi kèm FCM notification payload
///
/// Android 8+ DROP im lặng mọi notification trỏ tới channel chưa tồn tại, nên
/// kênh này phải được tạo sớm (xem `ensureAndroidNotificationChannel`).
///
/// v4: đổi từ chuông mặc định hệ thống sang chuông riêng của app
/// ([androidMessageSoundResource]). Bắt buộc phải lên version mới thay vì sửa
/// kênh cũ — xem ghi chú "khoá cấu hình âm thanh" ở
/// [silentMessagesNotificationChannelId].
const String messagesNotificationChannelId = 'chat_messages_channel_v4';

/// Các kênh tin nhắn đời cũ, đã bị thay thế bởi [messagesNotificationChannelId].
///
/// Không xoá khỏi mã nguồn được: máy đã cài bản cũ vẫn còn các kênh này nằm
/// trong Cài đặt hệ thống (kèm chuông cũ) cho tới khi app chủ động xoá — xem
/// `ensureAndroidNotificationChannel`.
const List<String> legacyMessagesNotificationChannelIds = [
  'chat_messages_channel_v3',
];

/// Kênh song song, giống hệt kênh trên nhưng KHÔNG phát âm thanh — dùng khi
/// người dùng tắt "phát âm thanh khi có tin nhắn mới".
///
/// Phải là kênh riêng chứ không thể tắt tiếng kênh cũ: Android khoá cấu hình âm
/// thanh của một channel ngay khi nó được tạo, app không sửa được nữa. Đổi hành
/// vi âm thanh về sau = thêm channel mới có version trong id.
const String silentMessagesNotificationChannelId = 'chat_messages_silent_v1';

/// Tên resource `res/raw/message_notification.wav` — chuông tin nhắn riêng của
/// app trên Android.
///
/// PHẢI là raw resource chứ không dùng được asset Flutter: notification do hệ
/// điều hành phát, nó không đọc được file nằm trong `flutter_assets`. File này
/// là bản sao của `assets/sounds/message_notification.wav` (chuông in-app) —
/// đổi chuông thì phải thay CẢ HAI rồi bump [messagesNotificationChannelId].
const String androidMessageSoundResource = 'message_notification';

/// Tên file chuông tin nhắn trên iOS, dùng cho cả local notification lẫn trường
/// `sound` của APNs payload do backend gửi.
///
/// iOS chỉ tìm file này trong bundle app hoặc thư mục `Library/Sounds` của
/// container — app tự chép asset sang đó lúc khởi động (xem
/// `NotificationService.installIosMessageSound`). Thiếu file thì hệ điều hành
/// tự lùi về chuông mặc định, không mất thông báo.
const String iosMessageSoundFileName = 'message_notification.wav';
