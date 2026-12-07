/// Đặt một ảnh lên clipboard hệ thống để dán được sang app khác (Word, Zalo,
/// trình chỉnh ảnh…).
///
/// Hai nhánh nền tảng cùng cung cấp:
/// - `bool get supportsImageClipboard` — nền tảng có ghi ảnh được không; dùng
///   để ẩn mục menu thay vì để người dùng bấm rồi không có gì xảy ra.
/// - `Future<bool> copyImageToClipboard(Uint8List bytes, {required String mime})`
///   — `false` khi hệ điều hành / trình duyệt từ chối.
library;

export 'image_clipboard_io.dart'
    if (dart.library.html) 'image_clipboard_web.dart';
