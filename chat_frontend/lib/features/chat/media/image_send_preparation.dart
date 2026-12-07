import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show TargetPlatform, compute, defaultTargetPlatform, kIsWeb;
// XFile do flutter_image_compress re-export; import thêm image_picker chỉ để
// lấy đúng kiểu này là thừa (analyzer cảnh báo).
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image/image.dart' as img;

/// Ảnh đã sẵn sàng để tải lên: bytes cùng tên và mime khớp với nội dung thật.
class PreparedImage {
  final Uint8List bytes;
  final String name;
  final String mimeType;

  const PreparedImage({
    required this.bytes,
    required this.name,
    required this.mimeType,
  });
}

const int _maxEdgePixels = 1600;
const int _jpegQuality = 80;

/// Chuẩn bị một ảnh vừa chọn để gửi đi.
///
/// Ảnh tĩnh được transcode sang JPEG vì hai lý do: ảnh gốc iPhone là HEIC mà
/// Android/web không render được, và ảnh máy ảnh thường nặng vô ích cho một tin
/// nhắn.
///
/// GIF thì **giữ nguyên bytes gốc** — JPEG chỉ chứa một khung hình, transcode
/// sẽ biến ảnh động thành ảnh tĩnh. Trên web cũng giữ nguyên: bộ nén native
/// không chạy ở đó.
Future<PreparedImage> prepareImageForSend(XFile file) async {
  final bytes = await file.readAsBytes();
  if (kIsWeb || _isAnimatedFormat(file)) {
    return _asOriginal(file, bytes);
  }

  final jpegBytes = await _transcodeToJpeg(file, bytes);
  // Không transcode được (định dạng lạ, ảnh hỏng) thì gửi nguyên bản còn hơn
  // gắn nhãn .jpg cho bytes không phải JPEG — người nhận sẽ không mở được.
  if (jpegBytes == null) return _asOriginal(file, bytes);

  return PreparedImage(
    bytes: jpegBytes,
    name: 'image_${DateTime.now().millisecondsSinceEpoch}.jpg',
    mimeType: 'image/jpeg',
  );
}

PreparedImage _asOriginal(XFile file, Uint8List bytes) => PreparedImage(
  bytes: bytes,
  name: file.name,
  mimeType: file.mimeType ?? _guessMimeType(file.name),
);

/// Thu nhỏ + chuyển sang JPEG, trả `null` nếu không giải mã được.
Future<Uint8List?> _transcodeToJpeg(XFile file, Uint8List bytes) async {
  if (_hasNativeCompressor) {
    return FlutterImageCompress.compressWithFile(
      file.path,
      quality: _jpegQuality,
      minWidth: _maxEdgePixels,
      minHeight: _maxEdgePixels,
      format: CompressFormat.jpeg,
    );
  }
  return compute(_encodeResizedJpeg, bytes);
}

/// `flutter_image_compress` chỉ đăng ký plugin cho android/ios/macos (và web,
/// nhánh đã chặn ở trên). Gọi trên Windows/Linux rơi vào
/// `UnsupportedFlutterImageCompress` và ném `UnimplementedError` — đủ để hỏng
/// toàn bộ việc gửi ảnh trên bản desktop Windows.
bool get _hasNativeCompressor =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.macOS;

/// Bản thay thế thuần Dart cho bộ nén native, chạy trong isolate nền vì giải mã
/// một tấm ảnh chục megapixel trên main isolate làm khung hình đứng vài giây.
Uint8List? _encodeResizedJpeg(Uint8List original) {
  final decoded = img.decodeImage(original);
  if (decoded == null) return null;

  // Máy ảnh điện thoại ghi chiều xoay vào EXIF; JPEG mới không giữ nên phải
  // "nướng" phép xoay vào pixel trước, nếu không ảnh gửi đi bị nằm ngang.
  final oriented = img.bakeOrientation(decoded);
  final longestEdge = math.max(oriented.width, oriented.height);
  final resized = longestEdge <= _maxEdgePixels
      ? oriented
      : img.copyResize(
          oriented,
          width: oriented.width >= oriented.height ? _maxEdgePixels : null,
          height: oriented.height > oriented.width ? _maxEdgePixels : null,
          interpolation: img.Interpolation.average,
        );
  return img.encodeJpg(resized, quality: _jpegQuality);
}

/// Định dạng có thể chứa nhiều khung hình — nén lại là mất chuyển động.
bool _isAnimatedFormat(XFile file) {
  if (file.mimeType == 'image/gif') return true;
  final path = file.path.toLowerCase();
  return path.endsWith('.gif') || file.name.toLowerCase().endsWith('.gif');
}

String _guessMimeType(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  return 'image/jpeg';
}
