import '../../core/env.dart';

/// Ảnh bìa hồ sơ (tỉ lệ 3:1). Backend trả 2 cỡ render-ready; `null` ở chỗ dùng
/// nghĩa là người dùng chưa đặt ảnh bìa — giao diện vẽ dải màu mặc định.
class ProfileCover {
  const ProfileCover({required this.regularUrl, required this.largeUrl});

  /// Chiều rộng chia chiều cao — khớp `CoverSizes.ASPECT_RATIO` ở backend.
  static const double aspectRatio = 3;

  /// Chiều rộng (px thật) của bản [regularUrl] — vẽ rộng hơn thì dùng [largeUrl].
  static const double regularWidthPx = 720;

  final String regularUrl; // 720×240
  final String largeUrl; // 1500×500

  factory ProfileCover.fromJson(Map<String, dynamic> json) => ProfileCover(
    regularUrl: json['regularUrl'] as String,
    largeUrl: json['largeUrl'] as String,
  );

  static ProfileCover? fromJsonOrNull(Object? value) {
    if (value is Map<String, dynamic>) return ProfileCover.fromJson(value);
    return null;
  }

  Map<String, dynamic> toJson() => {
    'regularUrl': regularUrl,
    'largeUrl': largeUrl,
  };

  /// URL hợp với chiều rộng vẽ tính theo px thật (logical × devicePixelRatio).
  String urlForWidth(double physicalWidthPx) => Env.fixLocalhost(
    physicalWidthPx <= regularWidthPx ? regularUrl : largeUrl,
  );
}
