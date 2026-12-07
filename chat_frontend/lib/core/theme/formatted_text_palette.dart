import 'package:flutter/material.dart';

import '../text/text_format_tokens.dart';

/// Quy tên màu / bậc cỡ chữ của feature 040 ra màu và cỡ thật.
///
/// App hiện chỉ có giao diện sáng. Mỗi màu được chọn để đạt tương phản ≥ 4.5:1
/// (WCAG AA) trên CẢ ba nền chữ có thể nằm: bong bóng của mình (xanh nhạt),
/// bong bóng người khác và ô soạn (trắng), nền phụ (xám rất nhạt) — nên một màu
/// cho mọi nơi là đủ (FR-009). Test `formatted_text_palette_test.dart` khoá điều
/// này; khi thêm giao diện tối thì thêm bảng song song ở đây.
class FormattedTextPalette {
  FormattedTextPalette._();

  static const Map<TextColorToken, Color> _colors = {
    TextColorToken.red: Color(0xFFC62828),
    TextColorToken.orange: Color(0xFFA84E00),
    TextColorToken.yellow: Color(0xFF7A6200),
    TextColorToken.green: Color(0xFF137333),
    TextColorToken.blue: Color(0xFF0B57D0),
    TextColorToken.purple: Color(0xFF7B1FA2),
  };

  static Color colorOf(TextColorToken token) => _colors[token]!;

  /// Hệ số so với cỡ gốc của nơi vẽ. Rất lớn ≤ 1.6 lần (FR-008).
  static double sizeFactorOf(TextSizeLevel? level) => switch (level) {
    TextSizeLevel.small => 0.86,
    null => 1.0,
    TextSizeLevel.large => 1.24,
    TextSizeLevel.extraLarge => 1.52,
  };

  /// Nền chữ có thể nằm — dùng cho test tương phản.
  static const List<Color> backgroundsUnderText = [
    Color(0xFFE5F1FF), // AppColors.bubbleMe
    Color(0xFFFFFFFF), // AppColors.bubblePeer / ô soạn
    Color(0xFFF7F8FA), // AppColors.paneAltBg
  ];
}
