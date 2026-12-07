# Research: Ảnh đại diện trên thông báo tin nhắn

Ngày: 2026-08-05 | Feature: [spec.md](spec.md)

Tất cả các điểm "NEEDS CLARIFICATION" tiềm ẩn trong Technical Context đã được giải quyết bằng cách đọc trực tiếp mã nguồn hiện có — không có phần nào cần giả định mù.

## 1. Nguồn ảnh đại diện — có cần xác thực không?

**Decision**: Dùng thẳng `AvatarDto.smallUrl` (bản 64px) hiện có, KHÔNG cần token/JWT để tải.

**Rationale**: [AvatarProperties.java:14](../../chat-backend/src/main/java/com/example/chat/avatar/AvatarProperties.java) ghi rõ bucket avatar là "public-read". `AvatarDto.of()` build URL từ `AvatarProperties.publicBaseUrl()` (vd `http://localhost:9000/avatars`) — không đi qua endpoint có `AuthFilter`. `UserSearchService` đã dùng đúng pattern này (`AvatarDto.ofNullable("user", u.getAvatarBaseKey(), u.getAvatarMime(), avatarProperties.publicBaseUrl())`) để trả avatar cho kết quả tìm kiếm — không có bước xin quyền nào thêm.

**Ý nghĩa kiến trúc**: Vì ảnh công khai, iOS Notification Service Extension (chạy trong sandbox riêng, KHÔNG chia sẻ bộ nhớ/keychain với app chính trừ khi khai báo App Group) có thể tải ảnh trực tiếp từ URL trong payload mà không cần App Group để lấy JWT. Giảm hẳn một lớp phức tạp so với giả định ban đầu.

**Alternatives considered**: Proxy qua endpoint backend có auth — bị loại vì không cần thiết (ảnh vốn đã public) và sẽ buộc phải giải quyết bài toán chia sẻ credential giữa app và extension.

## 2. Kích thước ảnh dùng cho thông báo

**Decision**: Dùng `AvatarDto.smallUrl` (64px) — không tạo thêm size mới.

**Rationale**: [AvatarDto.java:9](../../chat-backend/src/main/java/com/example/chat/avatar/AvatarDto.java) đã định nghĩa 4 size (`small` 64px / `medium` 128px / `large` 256px / `xlarge` 512px). 64px đủ để nhận diện trên mọi kiểu hiển thị avatar-tròn-nhỏ của notification (Android largeIcon ~64-256dp tuỳ mật độ màn hình nhưng scale-down từ nguồn lớn hơn vẫn ổn; iOS/macOS/Windows đều tự resize khi hiển thị). Dùng size nhỏ nhất có sẵn giảm thời gian tải, khớp trực tiếp FR-008.

**Alternatives considered**: `mediumUrl` (128px) — cân nhắc nếu 64px hiển thị mờ trên desktop retina; để lại quyết định tinh chỉnh này cho bước implement/QA thủ công, không chặn thiết kế.

## 3. Backend — nơi build avatarUrl cho payload push

**Decision**: `MessagePushHandler` tự build avatarUrl bằng cách tái dùng `UserRepository` (đã inject sẵn) + `AvatarDto.ofNullable` + `AvatarProperties` (inject thêm).

**Rationale**: `MessagePushHandler.resolveSenderName()` đã gọi `userRepo.findById(fromUserId)` — cùng một lời gọi có thể lấy luôn `avatarBaseKey`/`avatarMime` của `User` record (đã có 2 field này từ Feature 015, xem [User.java:16-17](../../chat-backend/src/main/java/com/example/chat/user/User.java)). Không cần thêm repository hay service mới.

**Alternatives considered**: Thêm avatarUrl vào `ConversationSummaryRepository`/join query — phức tạp hơn không cần thiết vì `MessagePushHandler` đã có đủ dữ liệu qua `UserRepository`.

## 4. iOS — cách đính ảnh vào thông báo

**Decision**: Tạo target Xcode mới `NotificationServiceExtension` (`UNNotificationServiceExtension`, Swift). Backend bật `Aps.mutableContent(true)` khi data có avatarUrl.

**Rationale**: Đây là API DUY NHẤT Apple cung cấp để sửa nội dung thông báo (đính `UNNotificationAttachment`) trước khi hệ điều hành hiển thị — không có cách nào làm việc này từ phía Dart vì Dart không chạy khi app bị kill/nền và push có `alert` (xem hành vi hiện tại đã ghi trong `PushNotificationService.apnsConfigFor`, comment dòng ~168).

**Alternatives considered**: Chuyển toàn bộ iOS sang data-only + local notification tự vẽ (như Android) — bị loại vì đây là thay đổi hành vi rất lớn, rủi ro cao (mất tính năng iOS hiển thị native alert ổn định hiện có), vượt phạm vi feature "chỉ thêm avatar".

## 5. Android/macOS/Windows — API đính ảnh (đã xác minh trong pubspec.lock)

**Decision**: Thống nhất một luồng "tải ảnh về file cục bộ rồi trỏ platform API vào file đó" trên cả 3 nền tảng, thay vì giữ bytes trong RAM.

**Rationale** (đã đọc trực tiếp source code plugin đã pin trong `pubspec.lock`):
- Android (`flutter_local_notifications 22.0.0`): `AndroidNotificationDetails.largeIcon` nhận `AndroidBitmap<Object>?`; có sẵn `FilePathAndroidBitmap` (đường dẫn file) — dùng thay vì `ByteArrayAndroidBitmap` để nhất quán cách cache với 2 nền tảng kia.
- macOS (cùng package, `DarwinNotificationDetails.attachments`): `DarwinNotificationAttachment(filePath, ...)` — bắt buộc phải là **local file path**, không nhận URL từ xa.
- Windows (`flutter_local_notifications_windows 3.1.0`): `WindowsNotificationDetails.images: List<WindowsImage>`, `WindowsImage(uri, altText: ...)` nhận `Uri` — dùng `Uri.file(localPath, windows: true)`.

**Cách lấy file cục bộ**: `DefaultCacheManager().getSingleFile(avatarUrl)` (từ `cached_network_image`/`flutter_cache_manager`, đã có trong `pubspec.yaml`) — tự động cache theo URL, tránh tải lại cho tin nhắn liên tiếp của cùng người gửi.

**Timeout/fallback**: Bọc `getSingleFile()` bằng `Future.timeout()` với ngưỡng cấu hình được (đề xuất mặc định ngắn, quyết định cụ thể ở bước implement dựa trên đo thực tế để giữ SC-003 ≤ 3s); lỗi/timeout → bỏ qua tham số ảnh, notification vẫn hiển thị bình thường (đáp ứng FR-006).

**Alternatives considered**: Giữ bytes trong bộ nhớ cho Android (`ByteArrayAndroidBitmap`) — vẫn khả thi kỹ thuật nhưng làm 3 nền tảng dùng 2 chiến lược khác nhau (bytes vs file); thống nhất một chiến lược file-based giảm chỗ để bug và code trùng lặp hơn.

## 6. Android — luồng chạy khi app bị kill

**Decision**: Không cần thay đổi cơ chế nền tảng — `_firebaseMessagingBackgroundHandler` (top-level function, đã đăng ký qua `FirebaseMessaging.onBackgroundMessage`) chạy trong isolate riêng có đầy đủ plugin registration, gọi `http`/`flutter_cache_manager` bình thường được.

**Rationale**: Đây là cơ chế đã hoạt động cho toàn bộ luồng vẽ local notification hiện tại (kể cả khi app bị kill) — chỉ cần truyền thêm `avatarUrl` đọc từ `RemoteMessage.data` xuống `NotificationService.showLocalNotification()`.

## 7. Đồng bộ tin nhắn gộp (collapse theo hội thoại)

**Decision**: Vì mỗi hội thoại chỉ có một notification-id cố định (`chatId.hashCode`), việc gọi lại `showLocalNotification()` cho tin nhắn mới nhất tự động ghi đè — không cần logic đặc biệt để "chỉ hiện avatar mới nhất" (FR-005 tự động đúng theo cách `NotificationService` đã hoạt động, xem [notification_service_io.dart:323-337](../../chat_frontend/lib/services/notification_service_io.dart)).

**Rationale**: Xác nhận qua đọc trực tiếp `showLocalNotification()` — `id` được tính từ `chatId.hashCode`, mỗi lần `show()` cho cùng id sẽ thay thế thông báo cũ.
