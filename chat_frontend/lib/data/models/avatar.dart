import '../../core/env.dart';

/// Feature 015 — Avatar đa-size cho user và room.
///
/// Backend trả 4 URL render-ready (64/128/256/512 px). FE chọn URL theo kích
/// thước render thực tế để tiết kiệm băng thông + bộ nhớ. Khi entity chưa có
/// avatar, field này là `null` — widget tự render fallback chữ cái.
class Avatar {
  final String smallUrl; // 64 — bubble tin nhắn
  final String mediumUrl; // 128 — chat list, member list, header
  final String largeUrl; // 256 — trang Hồ sơ, Quản lý nhóm
  final String xlargeUrl; // 512 — fullscreen preview

  const Avatar({
    required this.smallUrl,
    required this.mediumUrl,
    required this.largeUrl,
    required this.xlargeUrl,
  });

  factory Avatar.fromJson(Map<String, dynamic> json) => Avatar(
    smallUrl: json['smallUrl'] as String,
    mediumUrl: json['mediumUrl'] as String,
    largeUrl: json['largeUrl'] as String,
    xlargeUrl: json['xlargeUrl'] as String,
  );

  /// Parse từ field có thể null trong JSON.
  static Avatar? fromJsonOrNull(Object? value) {
    if (value is Map<String, dynamic>) return Avatar.fromJson(value);
    return null;
  }

  /// Dựng Avatar từ một URL đơn (mọi size trỏ cùng ảnh) — dùng khi nguồn chỉ
  /// mang một URL, vd metadata participant trong cuộc gọi. Cho phép tái dùng các
  /// widget nhận [Avatar] (AvatarWithPresence) mà không cần đủ 4 size.
  factory Avatar.singleUrl(String url) =>
      Avatar(smallUrl: url, mediumUrl: url, largeUrl: url, xlargeUrl: url);

  /// Map size render (logical px) → URL phù hợp.
  ///
  /// Mọi size nhỏ (≤ 96 px: bubble tin nhắn, chat list, member list, header)
  /// đều dùng CHUNG `mediumUrl`. Lý do: cùng một người xuất hiện ở nhiều nơi với
  /// size khác nhau (list 48, header 40, bubble 28); nếu mỗi size một URL thì
  /// avatar phải tải & cache lại nhiều lần → mở chat lại thấy "chữ cái → 1-2s →
  /// ảnh". Gộp về một size giúp danh sách "hâm nóng" sẵn cache, mọi nơi khác
  /// hiện tức thì. Chênh lệch băng thông 64→128px không đáng kể.
  /// ≤ 96 px → medium (128); ≤ 192 px → large (256); còn lại → xlarge (512).
  String urlForSize(double sizePx) {
    String rawUrl;
    if (sizePx <= 96) {
      rawUrl = mediumUrl;
    } else if (sizePx <= 192) {
      rawUrl = largeUrl;
    } else {
      rawUrl = xlargeUrl;
    }
    return Env.fixLocalhost(rawUrl);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Avatar &&
          other.smallUrl == smallUrl &&
          other.mediumUrl == mediumUrl &&
          other.largeUrl == largeUrl &&
          other.xlargeUrl == xlargeUrl);

  @override
  int get hashCode => Object.hash(smallUrl, mediumUrl, largeUrl, xlargeUrl);

  Map<String, dynamic> toJson() => {
    'smallUrl': smallUrl,
    'mediumUrl': mediumUrl,
    'largeUrl': largeUrl,
    'xlargeUrl': xlargeUrl,
  };
}
