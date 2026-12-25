import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:chat_frontend/services/main_window_placement.dart';

void main() {
  const macScreen = Rect.fromLTWH(0, 30, 1920, 1115);

  Future<SharedPreferences> prefsWith(Rect? savedBounds) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    if (savedBounds != null) await saveMainWindowBounds(prefs, savedBounds);
    return prefs;
  }

  Future<Rect> restore(Rect saved, List<Rect> visibleAreas) async {
    final placement = restoreMainWindowPlacement(
      await prefsWith(saved),
      visibleAreas: visibleAreas,
    );
    return placement.position! & placement.size;
  }

  group('Mở lại cửa sổ chính ở khung đã lưu', () {
    test('Khung nằm trọn trong màn hình → giữ nguyên', () async {
      const saved = Rect.fromLTWH(200, 100, 1100, 760);

      expect(await restore(saved, const [macScreen]), saved);
    });

    test(
      'Cỡ toàn màn hình đi với vị trí cũ → kéo vào, không tràn mép phải',
      () async {
        const overflowing = Rect.fromLTWH(204, 30, 1920, 1170);

        expect(await restore(overflowing, const [macScreen]), macScreen);
      },
    );

    test('Cửa sổ lệch ra ngoài một phần → chỉ dời, không đổi cỡ', () async {
      const saved = Rect.fromLTWH(1500, 600, 1000, 750);

      expect(
        await restore(saved, const [macScreen]),
        const Rect.fromLTWH(920, 395, 1000, 750),
      );
    });

    test('Đang nằm ở màn hình phụ → vẫn mở ở màn hình phụ', () async {
      const leftScreen = Rect.fromLTWH(-1920, 0, 1920, 1040);
      const saved = Rect.fromLTWH(-1500, 200, 1100, 760);

      expect(await restore(saved, const [macScreen, leftScreen]), saved);
    });

    test('Màn hình phụ đã rút → đưa về màn hình còn lại', () async {
      const saved = Rect.fromLTWH(-1500, 200, 1100, 760);

      expect(
        await restore(saved, const [macScreen]),
        const Rect.fromLTWH(0, 200, 1100, 760),
      );
    });

    test('Không đọc được màn hình → dùng nguyên khung đã lưu', () async {
      const saved = Rect.fromLTWH(204, 30, 1920, 1170);

      expect(await restore(saved, const []), saved);
    });
  });

  test('Lần chạy đầu, chưa lưu gì → cỡ mặc định, đặt giữa màn hình', () async {
    final placement = restoreMainWindowPlacement(
      await prefsWith(null),
      visibleAreas: const [macScreen],
    );

    expect(placement.size, const Size(1000, 750));
    expect(placement.position, isNull);
  });
}
