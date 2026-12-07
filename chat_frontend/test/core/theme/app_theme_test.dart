import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/core/theme/app_theme.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  // Khách đề nghị quay về chữ của các bản trước (Inter nét Medium) sau khi bản
  // native thử dùng font hệ thống. Khoá lại cho từng nền tảng để lần sau có
  // "bám font hệ thống" thì test này đỏ trước khi tới tay khách.
  group('Chữ giao diện là Inter nét Medium trên mọi nền tảng', () {
    for (final platform in TargetPlatform.values) {
      test('${platform.name}: nội dung đọc dùng Inter, nét Medium', () {
        debugDefaultTargetPlatformOverride = platform;

        final bodyStyle = buildAppTheme().textTheme.bodyMedium!;

        expect(bodyStyle.fontFamily, 'Inter');
        expect(bodyStyle.fontWeight, FontWeight.w500);
      });
    }
  });

  // Trên iOS, một họ font engine không đăng ký (vd `CupertinoSystemText` của
  // Typography Material) lùi về font hệ thống khi KHÔNG họ font nào khớp. Khai
  // báo fallback emoji ở theme làm Apple Color Emoji khớp trước, nên dấu cách
  // và chữ số bị vẽ bằng font emoji (dãn rộng). Các test dưới đây giữ cho theme
  // iOS không khai báo fallback, còn nền tảng khác vẫn giữ.
  group('Font emoji dự phòng', () {
    test('iOS: theme không khai báo font fallback', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      final bodyStyle = buildAppTheme().textTheme.bodyMedium!;

      expect(bodyStyle.fontFamilyFallback, isNull);
    });

    test('Android: theme vẫn khai báo font emoji màu làm fallback', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      final bodyStyle = buildAppTheme().textTheme.bodyMedium!;

      expect(bodyStyle.fontFamilyFallback, contains('Noto Color Emoji'));
    });
  });
}
