import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Góc khung cắt mà người dùng đang kéo.
enum StickerCropCorner { topLeft, topRight, bottomLeft, bottomRight }

/// Feature 039 — Khung cắt sticker, toạ độ theo điểm ảnh của ảnh xem trước.
///
/// Toán thuần, tách khỏi widget để test được: mọi phép biến đổi luôn trả về
/// khung nằm trọn trong ảnh, mỗi cạnh ≥ [minSide] (hoặc bằng cạnh ảnh nếu ảnh
/// nhỏ hơn), tỉ lệ cạnh dài / cạnh ngắn ≤ [maxAspectRatio]. Máy chủ từ chối ảnh
/// quá 4:1, nên khung không được phép tạo ra ảnh như vậy.
@immutable
class StickerCropRect {
  /// Khớp `app.personal-sticker.max-aspect-ratio` của máy chủ.
  static const double maxAspectRatio = 4.0;

  /// Nhỏ hơn cỡ này sticker không còn đọc được, và núm kéo chồng lên nhau.
  static const double minSide = 32;

  final double left;
  final double top;
  final double width;
  final double height;

  const StickerCropRect({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  /// Vùng lớn nhất ở giữa ảnh mà tỉ lệ ≤ 4:1 — ảnh thường thì lấy cả ảnh, ảnh
  /// chụp màn hình cuộn dài thì lấy đoạn giữa.
  factory StickerCropRect.initialFor(Size image) {
    var width = image.width;
    var height = image.height;
    if (width > height * maxAspectRatio) width = height * maxAspectRatio;
    if (height > width * maxAspectRatio) height = width * maxAspectRatio;
    return StickerCropRect(
      left: (image.width - width) / 2,
      top: (image.height - height) / 2,
      width: width,
      height: height,
    );
  }

  Rect toRect() => Rect.fromLTWH(left, top, width, height);

  /// Kéo cả khung; kẹp để khung không trôi ra ngoài ảnh.
  StickerCropRect moveBy(Offset delta, Size bounds) {
    return StickerCropRect(
      left: (left + delta.dx).clamp(0.0, bounds.width - width),
      top: (top + delta.dy).clamp(0.0, bounds.height - height),
      width: width,
      height: height,
    );
  }

  /// Kéo một góc; góc đối diện đứng yên làm điểm neo.
  StickerCropRect resizeCorner(
    StickerCropCorner corner,
    Offset delta,
    Size bounds,
  ) {
    final rect = toRect();
    final growsRight =
        corner == StickerCropCorner.topRight ||
        corner == StickerCropCorner.bottomRight;
    final growsDown =
        corner == StickerCropCorner.bottomLeft ||
        corner == StickerCropCorner.bottomRight;
    final anchorX = growsRight ? rect.left : rect.right;
    final anchorY = growsDown ? rect.top : rect.bottom;
    final movingX = (growsRight ? rect.right : rect.left) + delta.dx;
    final movingY = (growsDown ? rect.bottom : rect.top) + delta.dy;

    final roomX = growsRight ? bounds.width - anchorX : anchorX;
    final roomY = growsDown ? bounds.height - anchorY : anchorY;
    final minWidth = math.min(minSide, roomX);
    final minHeight = math.min(minSide, roomY);
    var newWidth = (growsRight ? movingX - anchorX : anchorX - movingX).clamp(
      minWidth,
      roomX,
    );
    var newHeight = (growsDown ? movingY - anchorY : anchorY - movingY).clamp(
      minHeight,
      roomY,
    );
    if (newWidth > newHeight * maxAspectRatio) {
      newWidth = newHeight * maxAspectRatio;
    }
    if (newHeight > newWidth * maxAspectRatio) {
      newHeight = newWidth * maxAspectRatio;
    }

    return StickerCropRect(
      left: growsRight ? anchorX : anchorX - newWidth,
      top: growsDown ? anchorY : anchorY - newHeight,
      width: newWidth,
      height: newHeight,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StickerCropRect &&
      other.left == left &&
      other.top == top &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(left, top, width, height);

  @override
  String toString() => 'StickerCropRect($left, $top, ${width}x$height)';
}
