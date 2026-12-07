/// Một GIF trong tab GIF, lấy từ kho ngoài qua backend.
///
/// Chỉ mang [slug] và ảnh xem trước: URL file gốc không đi qua client. Khi
/// người dùng chọn, client gửi lại [slug] và backend tự tải bản đầy đủ về kho
/// lưu trữ của hệ thống.
class GifItem {
  final String slug;
  final String title;
  final String previewUrl;
  final int previewWidth;
  final int previewHeight;

  const GifItem({
    required this.slug,
    required this.title,
    required this.previewUrl,
    required this.previewWidth,
    required this.previewHeight,
  });

  factory GifItem.fromJson(Map<String, dynamic> json) => GifItem(
    slug: json['slug'] as String,
    title: (json['title'] as String?) ?? '',
    previewUrl: json['previewUrl'] as String,
    previewWidth: (json['previewWidth'] as num?)?.toInt() ?? 0,
    previewHeight: (json['previewHeight'] as num?)?.toInt() ?? 0,
  );

  /// Tỉ lệ khung để lưới giữ đúng dáng ảnh; thiếu kích thước thì coi như vuông.
  double get aspectRatio {
    if (previewWidth <= 0 || previewHeight <= 0) return 1;
    return previewWidth / previewHeight;
  }
}

/// Một trang kết quả. [hasNext] để biết còn nạp thêm được khi cuộn tới đáy.
class GifPage {
  final List<GifItem> items;
  final int page;
  final bool hasNext;

  const GifPage({
    required this.items,
    required this.page,
    required this.hasNext,
  });

  factory GifPage.fromJson(Map<String, dynamic> json) => GifPage(
    items: (json['items'] as List)
        .cast<Map<String, dynamic>>()
        .map(GifItem.fromJson)
        .toList(),
    page: (json['page'] as num?)?.toInt() ?? 1,
    hasNext: (json['hasNext'] as bool?) ?? false,
  );

  static const empty = GifPage(items: [], page: 1, hasNext: false);
}
