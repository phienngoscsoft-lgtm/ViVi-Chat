/// Từ vựng định dạng chữ của feature 040 — mã JSON trao đổi với máy chủ.
///
/// Nằm ở `core/` vì cả `data` (model đọc/ghi JSON) lẫn `core/theme` (quy ra màu,
/// cỡ thật) đều cần, mà `core` không được phụ thuộc ngược lên `data`.
library;

/// Cỡ chữ theo bậc. Không có giá trị nào = cỡ Thường.
enum TextSizeLevel {
  small('sm'),
  large('lg'),
  extraLarge('xl');

  const TextSizeLevel(this.code);

  /// Mã JSON — khớp `MessageTextFormat.TextSize` ở backend.
  final String code;

  static TextSizeLevel? fromCode(Object? code) =>
      values.where((level) => level.code == code).firstOrNull;
}

/// Màu chữ theo TÊN. Màu thật do `FormattedTextPalette` quy ra theo nền, nên
/// người gửi không thể giấu chữ bằng màu trùng nền.
enum TextColorToken {
  red,
  orange,
  yellow,
  green,
  blue,
  purple;

  /// Mã JSON — khớp `MessageTextFormat.TextColor` ở backend.
  String get code => name;

  static TextColorToken? fromCode(Object? code) =>
      values.where((color) => color.code == code).firstOrNull;
}

/// Loại mục danh sách.
enum ListType {
  bullet,
  ordered;

  String get code => name;

  static ListType? fromCode(Object? code) =>
      values.where((type) => type.code == code).firstOrNull;
}

/// Cấp lồng danh sách cho phép (FR-010).
const int kMinListLevel = 1;
const int kMaxListLevel = 3;
