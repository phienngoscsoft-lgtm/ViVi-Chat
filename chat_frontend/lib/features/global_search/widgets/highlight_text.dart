import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Hiển thị [text] với mọi đoạn khớp [query] được tô màu brand (Zalo-style).
///
/// Khớp **case-insensitive** trên ký tự — không xử lý dấu thanh / chữ in hoa
/// vì server đã lower-case khi LIKE; client chỉ cần khớp y nguyên substring
/// để đảm bảo phần highlight = phần server match.
class HighlightText extends StatelessWidget {
  const HighlightText({
    super.key,
    required this.text,
    required this.query,
    this.style,
    this.highlightStyle,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
  });

  final String text;
  final String query;
  final TextStyle? style;
  final TextStyle? highlightStyle;
  final int? maxLines;
  final TextOverflow overflow;

  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    final hi =
        highlightStyle ??
        base.copyWith(color: AppColors.brandBlue, fontWeight: FontWeight.w600);

    final spans = _splitWithHighlight(text, query, base, hi);
    return Text.rich(
      TextSpan(children: spans),
      maxLines: maxLines,
      overflow: overflow,
    );
  }

  /// Tách [text] thành chuỗi TextSpan: phần khớp dùng [hi], phần còn lại dùng
  /// [base]. Trả về span đơn nếu query rỗng / không tìm thấy match.
  static List<TextSpan> _splitWithHighlight(
    String text,
    String query,
    TextStyle base,
    TextStyle hi,
  ) {
    if (query.isEmpty || text.isEmpty) {
      return [TextSpan(text: text, style: base)];
    }
    final hayLower = text.toLowerCase();
    final needle = query.toLowerCase();
    final result = <TextSpan>[];
    int cursor = 0;
    while (cursor < text.length) {
      final idx = hayLower.indexOf(needle, cursor);
      if (idx < 0) {
        result.add(TextSpan(text: text.substring(cursor), style: base));
        break;
      }
      if (idx > cursor) {
        result.add(TextSpan(text: text.substring(cursor, idx), style: base));
      }
      result.add(
        TextSpan(text: text.substring(idx, idx + needle.length), style: hi),
      );
      cursor = idx + needle.length;
    }
    return result;
  }
}
