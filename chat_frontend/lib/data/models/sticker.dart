import 'dart:math' as math;

import '../../core/env.dart';

/// Feature 011 — Metadata 1 sticker. Mirror shape của `StickerDtos.StickerRef`
/// backend. Render bubble + grid picker đều dùng class này.
class Sticker {
  final String id;
  final String url;
  final String mime;
  final int width;
  final int height;

  /// Feature 039 — sticker cá nhân ("Sticker của tôi") hay sticker hệ thống.
  /// Chỉ tin sticker cá nhân mới có mục "Lưu thành sticker".
  final bool personal;

  const Sticker({
    required this.id,
    required this.url,
    required this.mime,
    required this.width,
    required this.height,
    this.personal = false,
  });

  factory Sticker.fromJson(Map<String, dynamic> json) => Sticker(
    id: json['id'] as String,
    url: Env.fixLocalhost(json['url'] as String),
    mime: json['mime'] as String,
    width: (json['width'] as num).toInt(),
    height: (json['height'] as num).toInt(),
    // Bản backend cũ (trước 039) không gửi trường này — mọi sticker là hệ thống.
    personal: json['personal'] as bool? ?? false,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'url': url,
    'mime': mime,
    'width': width,
    'height': height,
    'personal': personal,
  };

  /// Bubble sticker được vẽ với diện tích bằng hình vuông cạnh [targetSide],
  /// giữ aspect ratio gốc. Tính theo diện tích chứ không cap cạnh dài: cap cạnh
  /// dài làm sticker dáng đứng (ảnh thật có chữ trong bong bóng thoại) bị hẹp
  /// còn ~100px bề ngang, khó đọc, trong khi sticker vuông lại to.
  static const double targetSide = 240;

  /// Trần cạnh dài — sticker rất dẹt / rất cao không chiếm hết khung chat.
  static const double maxSide = 300;

  /// Vd 256×256 → 240×240; 256×320 → ~215×268; 100×50 → 300×150 (chạm trần).
  /// Trả tuple `(renderWidth, renderHeight)`. Nếu width/height ≤ 0 (sanity),
  /// fallback vuông [targetSide].
  ({double width, double height}) renderSize() {
    if (width <= 0 || height <= 0) {
      return (width: targetSide, height: targetSide);
    }
    final aspectRoot = math.sqrt(width / height);
    final w = targetSide * aspectRoot;
    final h = targetSide / aspectRoot;
    final shrink = math.min(1.0, maxSide / math.max(w, h));
    return (width: w * shrink, height: h * shrink);
  }
}
