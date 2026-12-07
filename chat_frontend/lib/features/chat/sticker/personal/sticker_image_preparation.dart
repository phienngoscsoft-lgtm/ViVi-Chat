import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'sticker_crop_rect.dart';

/// Trần chống "bom ảnh" trên máy — cùng trần với avatar phía máy chủ. Ảnh chụp
/// điện thoại hiện nay tối đa khoảng 50MP; vượt 100MP gần như chắc chắn là ảnh
/// cố tình phình (FR-007).
const int stickerMaxSourcePixels = 100000000;

/// Cạnh dài của ảnh xem trước trong bước cắt. Đủ nét để cắt một vùng nhỏ của ảnh
/// lớn mà vẫn ra 512px, mà không giữ cả ảnh 48MP trong bộ nhớ.
const int stickerPreviewMaxEdge = 2048;

/// Khớp `app.personal-sticker.output-max-edge` của máy chủ (FR-008).
const int stickerOutputMaxEdge = 512;

const int _jpegQuality = 90;
const int _opaqueAlpha = 255;

// Chữ ký đầu file của các định dạng cần phân biệt khi báo lỗi.
const List<int> _jpegSignature = [0xFF, 0xD8, 0xFF];
const List<int> _pngSignature = [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
];
const List<int> _gifSignature = [0x47, 0x49, 0x46, 0x38]; // "GIF8"
const List<int> _riffSignature = [0x52, 0x49, 0x46, 0x46]; // "RIFF"
const List<int> _webpSignature = [0x57, 0x45, 0x42, 0x50]; // "WEBP"
const int _webpSignatureOffset = 8;
const String _gifExtension = '.gif';

/// Ảnh vượt [stickerMaxSourcePixels] — từ chối trước khi giải mã.
class StickerSourceTooLargeException implements Exception {
  const StickerSourceTooLargeException();
}

/// File mang chữ ký JPG/PNG/WebP nhưng không giải mã được — ảnh hỏng.
class StickerSourceUnreadableException implements Exception {
  const StickerSourceUnreadableException();
}

/// File không phải định dạng ảnh mà thiết bị đọc được (TIFF, SVG, HEIC trên
/// Windows, hoặc không phải ảnh).
class StickerSourceUnsupportedFormatException implements Exception {
  const StickerSourceUnsupportedFormatException();
}

/// Ảnh GIF — bản này sticker chỉ là ảnh tĩnh và không nhận GIF (spec, Edge Cases).
class StickerSourceGifException implements Exception {
  const StickerSourceGifException();
}

/// Ảnh nguồn đã giải mã sẵn ở cỡ xem trước, dùng cho cả khung cắt lẫn bước xuất.
class StickerSource {
  final ui.Image preview;

  /// Ảnh gốc có nhiều khung hình (WebP động, PNG động). Sticker chỉ giữ khung
  /// đầu, nên bước cắt phải nói trước cho người dùng.
  final bool isAnimated;

  StickerSource(this.preview, {this.isAnimated = false});

  ui.Size get size =>
      ui.Size(preview.width.toDouble(), preview.height.toDouble());

  void dispose() => preview.dispose();
}

/// Ảnh sticker đã cắt + thu nhỏ, sẵn sàng tải lên.
class PreparedSticker {
  final Uint8List bytes;
  final String mimeType;

  const PreparedSticker({required this.bytes, required this.mimeType});

  String get fileName =>
      mimeType == 'image/png' ? 'sticker.png' : 'sticker.jpg';
}

/// Giải mã ảnh người dùng chọn bằng bộ giải mã của engine Flutter.
///
/// Không dùng package `image` ở bước này: nó giải mã ảnh 48MP mất vài giây và
/// vài trăm MB (nhất là trên web), lại không đọc được HEIC. Engine dùng bộ giải
/// mã native / trình duyệt, áp hướng xoay EXIF, giữ kênh alpha, và giải mã thẳng
/// ra cỡ xem trước. Kích thước được kiểm trong callback — trước khi giải mã.
///
/// [fileName] là tên file người dùng chọn (nếu có). Bộ chọn ảnh của Android mã
/// hoá lại mọi ảnh thành PNG/JPEG nhưng giữ nguyên tên, nên GIF ở đó chỉ còn
/// nhận ra được qua đuôi file.
Future<StickerSource> decodeStickerSource(
  Uint8List bytes, {
  String? fileName,
}) async {
  if (_isGif(bytes, fileName)) throw const StickerSourceGifException();
  var tooLarge = false;
  ui.Codec codec;
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (intrinsicWidth, intrinsicHeight) {
        if (intrinsicWidth * intrinsicHeight > stickerMaxSourcePixels) {
          tooLarge = true;
          return const ui.TargetImageSize(width: 1, height: 1);
        }
        return _previewTargetSize(intrinsicWidth, intrinsicHeight);
      },
    );
  } catch (_) {
    throw _undecodableSourceException(bytes);
  }
  try {
    if (tooLarge) throw const StickerSourceTooLargeException();
    final frame = await codec.getNextFrame();
    return StickerSource(frame.image, isAnimated: codec.frameCount > 1);
  } on StickerSourceTooLargeException {
    rethrow;
  } catch (_) {
    throw _undecodableSourceException(bytes);
  } finally {
    codec.dispose();
  }
}

bool _isGif(Uint8List bytes, String? fileName) =>
    _hasSignature(bytes, _gifSignature) ||
    (fileName?.toLowerCase().endsWith(_gifExtension) ?? false);

/// Giải mã thất bại: tách "ảnh hỏng" khỏi "định dạng thiết bị không đọc được" để
/// câu báo nói đúng việc cần làm — thử ảnh khác, hay đổi sang định dạng khác.
Exception _undecodableSourceException(Uint8List bytes) {
  final isKnownFormat =
      _hasSignature(bytes, _jpegSignature) ||
      _hasSignature(bytes, _pngSignature) ||
      (_hasSignature(bytes, _riffSignature) &&
          _hasSignature(bytes, _webpSignature, offset: _webpSignatureOffset));
  return isKnownFormat
      ? const StickerSourceUnreadableException()
      : const StickerSourceUnsupportedFormatException();
}

bool _hasSignature(Uint8List bytes, List<int> signature, {int offset = 0}) {
  if (bytes.length < offset + signature.length) return false;
  for (var i = 0; i < signature.length; i++) {
    if (bytes[offset + i] != signature[i]) return false;
  }
  return true;
}

/// Chỉ đặt MỘT chiều đích: engine tự giữ tỉ lệ. Đặt cả hai chiều theo kích thước
/// header (chưa xoay EXIF) sẽ bóp méo ảnh chụp dọc.
ui.TargetImageSize _previewTargetSize(int width, int height) {
  final longEdge = math.max(width, height);
  if (longEdge <= stickerPreviewMaxEdge) return const ui.TargetImageSize();
  return width >= height
      ? const ui.TargetImageSize(width: stickerPreviewMaxEdge)
      : const ui.TargetImageSize(height: stickerPreviewMaxEdge);
}

/// Cắt [crop] khỏi ảnh xem trước rồi xuất sticker. Phần nặng chạy trong isolate
/// nền để khung hình không đứng.
Future<PreparedSticker> prepareStickerUpload(
  StickerSource source,
  StickerCropRect crop,
) async {
  final rgba = await source.preview.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  if (rgba == null) throw const StickerSourceUnreadableException();
  final request = StickerEncodeRequest(
    rgba: rgba.buffer.asUint8List(),
    sourceWidth: source.preview.width,
    sourceHeight: source.preview.height,
    cropLeft: crop.left.round(),
    cropTop: crop.top.round(),
    cropWidth: math.max(1, crop.width.round()),
    cropHeight: math.max(1, crop.height.round()),
  );
  return compute(buildStickerBytes, request);
}

/// Dữ liệu gửi sang isolate: điểm ảnh RGBA thô + vùng cắt (điểm ảnh nguồn).
class StickerEncodeRequest {
  final Uint8List rgba;
  final int sourceWidth;
  final int sourceHeight;
  final int cropLeft;
  final int cropTop;
  final int cropWidth;
  final int cropHeight;

  const StickerEncodeRequest({
    required this.rgba,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.cropLeft,
    required this.cropTop,
    required this.cropWidth,
    required this.cropHeight,
  });
}

/// Cắt → thu cạnh dài về ≤ 512 (không phóng to) → PNG nếu có điểm ảnh trong
/// suốt, JPEG nếu không (FR-008/009). Hàm thuần để chạy trong isolate và test.
///
/// Máy chủ vẫn kiểm và mã hoá lại — bước này chỉ để tải lên nhẹ và nhanh.
PreparedSticker buildStickerBytes(StickerEncodeRequest request) {
  final source = img.Image.fromBytes(
    width: request.sourceWidth,
    height: request.sourceHeight,
    bytes: request.rgba.buffer,
    bytesOffset: request.rgba.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  final cropped = img.copyCrop(
    source,
    x: request.cropLeft,
    y: request.cropTop,
    width: request.cropWidth,
    height: request.cropHeight,
  );
  final fitted = _fitWithinOutputEdge(cropped);
  if (_hasTransparentPixel(fitted)) {
    return PreparedSticker(bytes: img.encodePng(fitted), mimeType: 'image/png');
  }
  return PreparedSticker(
    bytes: img.encodeJpg(fitted, quality: _jpegQuality),
    mimeType: 'image/jpeg',
  );
}

img.Image _fitWithinOutputEdge(img.Image image) {
  if (math.max(image.width, image.height) <= stickerOutputMaxEdge) {
    return image;
  }
  final landscape = image.width >= image.height;
  return img.copyResize(
    image,
    width: landscape ? stickerOutputMaxEdge : null,
    height: landscape ? null : stickerOutputMaxEdge,
    interpolation: img.Interpolation.average,
  );
}

bool _hasTransparentPixel(img.Image image) {
  for (final pixel in image) {
    if (pixel.a < _opaqueAlpha) return true;
  }
  return false;
}
