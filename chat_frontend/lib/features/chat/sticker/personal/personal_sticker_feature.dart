import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Feature 039 — công tắc cho ba lối vào sticker cá nhân: mục "Của tôi",
/// nút "+" tạo sticker và "Lưu thành sticker" trong menu tin. Mặc định bật.
///
/// Giữ công tắc vì bản build trỏ tới máy chủ chưa có API `/api/stickers/mine`
/// sẽ nhận 404 ở cả ba lối vào — khi đó build kèm
/// `--dart-define=PERSONAL_STICKERS=false`. Tắt thì sticker cá nhân đã gửi vẫn
/// hiển thị trong tin nhắn.
///
/// Là provider (không phải hằng) để test tắt/bật được mà không cần dart-define.
final personalStickersEnabledProvider = Provider<bool>(
  (ref) => const bool.fromEnvironment('PERSONAL_STICKERS', defaultValue: true),
);
