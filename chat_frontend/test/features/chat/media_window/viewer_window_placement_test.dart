import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/chat/media_window/viewer_window_placement.dart';

void main() {
  const fullHdScreen = Rect.fromLTWH(0, 25, 1920, 1015);

  group('viewerWindowFillBounds — cửa sổ ảnh phủ kín màn hình lần đầu', () {
    test(
      'Cửa sổ chính nhỏ → cửa sổ ảnh vẫn phủ kín vùng làm việc (kiểu Zalo)',
      () {
        const smallMainWindow = Rect.fromLTWH(700, 300, 900, 600);

        final placed = viewerWindowFillBounds(
          mainWindow: smallMainWindow,
          visibleAreas: const [fullHdScreen],
        );

        expect(
          placed,
          fullHdScreen,
          reason: 'cửa sổ chat nhỏ không được kéo theo ảnh nhỏ',
        );
      },
    );

    test('Hai màn hình → phủ màn hình đang chứa cửa sổ chính', () {
      const leftScreen = Rect.fromLTWH(-1920, 0, 1920, 1040);
      const mainWindow = Rect.fromLTWH(-1500, 200, 1100, 760);

      final placed = viewerWindowFillBounds(
        mainWindow: mainWindow,
        visibleAreas: const [fullHdScreen, leftScreen],
      );

      expect(placed, leftScreen);
    });

    test('Tâm cửa sổ chính lọt khe giữa các màn hình → dùng màn hình đầu', () {
      const offScreenMainWindow = Rect.fromLTWH(3000, 3000, 800, 600);

      final placed = viewerWindowFillBounds(
        mainWindow: offScreenMainWindow,
        visibleAreas: const [fullHdScreen],
      );

      expect(
        placed,
        fullHdScreen,
        reason: 'nút X của cửa sổ ảnh phải nằm trong màn hình',
      );
    });

    test('Không đọc được màn hình → rơi về cỡ thường quanh cửa sổ chính', () {
      const mainWindow = Rect.fromLTWH(700, 300, 420, 520);

      final placed = viewerWindowFillBounds(
        mainWindow: mainWindow,
        visibleAreas: const [],
      );

      expect(placed.size, const Size(1000, 720));
      expect(placed.center, mainWindow.center);
    });
  });

  group('viewerWindowNormalBounds — cỡ khi bỏ phóng to (Windows/Linux)', () {
    test('Cửa sổ chính đủ lớn → chồng khít lên cửa sổ chính', () {
      const mainWindow = Rect.fromLTWH(200, 100, 1200, 800);

      final placed = viewerWindowNormalBounds(
        mainWindow: mainWindow,
        visibleAreas: const [fullHdScreen],
      );

      expect(placed, mainWindow);
    });

    test('Cửa sổ chính thu nhỏ → nới tới cỡ tối thiểu, cùng tâm', () {
      const mainWindow = Rect.fromLTWH(700, 300, 420, 520);

      final placed = viewerWindowNormalBounds(
        mainWindow: mainWindow,
        visibleAreas: const [fullHdScreen],
      );

      expect(placed.size, const Size(1000, 720));
      expect(placed.center, mainWindow.center);
    });

    test('Cửa sổ chính sát mép phải → bị đẩy vào trong màn hình', () {
      const mainWindow = Rect.fromLTWH(1600, 600, 420, 520);

      final placed = viewerWindowNormalBounds(
        mainWindow: mainWindow,
        visibleAreas: const [fullHdScreen],
      );

      expect(
        fullHdScreen.contains(placed.topLeft) &&
            placed.right <= fullHdScreen.right &&
            placed.bottom <= fullHdScreen.bottom,
        isTrue,
        reason: 'nút X của cửa sổ ảnh phải nằm trong màn hình',
      );
    });

    test('Màn hình laptop nhỏ hơn cỡ tối thiểu → không vượt vùng làm việc', () {
      const laptop = Rect.fromLTWH(0, 0, 1366, 728);

      final placed = viewerWindowNormalBounds(
        mainWindow: laptop,
        visibleAreas: const [laptop],
      );

      expect(placed, laptop);
    });
  });
}
