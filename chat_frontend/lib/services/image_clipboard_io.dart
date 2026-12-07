import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:pasteboard/pasteboard.dart';

/// Linux không có nhánh `writeImage` trong plugin `pasteboard` — gọi vào đó
/// chỉ im lặng không làm gì, nên mục "Copy hình ảnh" phải ẩn hẳn ở đó thay vì
/// bấm xong không thấy chuyện gì xảy ra.
bool get supportsImageClipboard =>
    Platform.isWindows ||
    Platform.isMacOS ||
    Platform.isAndroid ||
    Platform.isIOS;

/// Đặt ảnh lên clipboard hệ thống.
///
/// [mime] không dùng tới ở nhánh native: cả GDI+ (Windows) lẫn
/// `NSImage`/`UIImage`/`BitmapFactory` đều nhận dạng định dạng theo nội dung
/// tệp. Tham số vẫn có mặt để hai nhánh nền tảng dùng chung một chữ ký.
Future<bool> copyImageToClipboard(
  Uint8List bytes, {
  required String mime,
}) async {
  if (!supportsImageClipboard || bytes.isEmpty) return false;
  try {
    await Pasteboard.writeImage(bytes);
    return true;
  } catch (error) {
    debugPrint('[ImageClipboard] Không đặt được ảnh lên clipboard: $error');
    return false;
  }
}
