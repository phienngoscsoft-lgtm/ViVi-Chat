import 'package:chat_frontend/core/text/text_format_tokens.dart';
import 'package:chat_frontend/core/theme/formatted_text_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tỉ lệ tương phản WCAG giữa hai màu.
double contrastRatio(Color a, Color b) {
  final lighter = a.computeLuminance() > b.computeLuminance() ? a : b;
  final darker = identical(lighter, a) ? b : a;
  return (lighter.computeLuminance() + 0.05) /
      (darker.computeLuminance() + 0.05);
}

void main() {
  group('FormattedTextPalette', () {
    // FR-009: mỗi màu đọc rõ trên mọi nền chữ có thể nằm.
    for (final token in TextColorToken.values) {
      test('màu ${token.code} đạt tương phản ≥ 4.5:1 trên mọi nền chữ', () {
        for (final background in FormattedTextPalette.backgroundsUnderText) {
          expect(
            contrastRatio(FormattedTextPalette.colorOf(token), background),
            greaterThanOrEqualTo(4.5),
            reason: 'nền $background',
          );
        }
      });
    }

    test('cỡ Rất lớn không quá 1.6 lần cỡ Thường (FR-008)', () {
      expect(
        FormattedTextPalette.sizeFactorOf(TextSizeLevel.extraLarge),
        lessThanOrEqualTo(1.6),
      );
      expect(FormattedTextPalette.sizeFactorOf(null), 1.0);
    });
  });
}
