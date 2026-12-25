import 'package:chat_frontend/features/chat/album_layout.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Quy tắc xếp ảnh trong một cụm theo dáng ảnh, đối chiếu với các cụm chụp từ
/// Zalo PC (24/12/2026).
void main() {
  const width = 446.0;
  const gap = kAlbumTileGap;

  /// Tỉ lệ w/h của vài dáng ảnh hay gặp.
  const phoneScreenshot = 1080 / 2340;
  const photo = 4 / 3;
  const desktopScreenshot = 16 / 9;
  const tableStrip = 5.1;

  AlbumLayout layoutOf(List<double?> aspects) =>
      computeAlbumLayout(aspectRatios: aspects, width: width);

  List<int> rowSizesOf(AlbumLayout layout) => [
    for (final row in layout.rows) row.length,
  ];

  double usedWidthOf(List<Size> row) =>
      row.fold(0.0, (sum, tile) => sum + tile.width) + gap * (row.length - 1);

  group('Khớp các cụm chụp từ Zalo', () {
    test('Sáu ảnh màn hình máy tính → mỗi ảnh một hàng', () {
      final layout = layoutOf([1.8, 2.8, tableStrip, tableStrip, 1.54, 5.3]);

      expect(rowSizesOf(layout), [1, 1, 1, 1, 1, 1]);
    });

    test('Bốn ảnh ngang, hai ảnh giữa bớt ngang → 1 + 2 + 1', () {
      expect(rowSizesOf(layoutOf([2.0, 1.4, 1.83, 1.6])), [1, 2, 1]);
    });

    test('Một ảnh ngang + hai ảnh chụp điện thoại → chung một hàng', () {
      final layout = layoutOf([1.54, phoneScreenshot, phoneScreenshot]);

      expect(rowSizesOf(layout), [3]);
    });

    test('12 ảnh chụp điện thoại → ô vuông, 3 hàng, mỗi hàng 4 ảnh', () {
      final layout = layoutOf(List.filled(12, phoneScreenshot));

      expect(rowSizesOf(layout), [4, 4, 4]);
      for (final tile in layout.rows.expand((row) => row)) {
        expect(tile, const Size.square(kAlbumMaxSquareTile));
      }
    });
  });

  group('Ô vuông cho ảnh dọc', () {
    test('Từ 4 ảnh dọc → ô vuông trên một hàng', () {
      final layout = layoutOf(List.filled(4, phoneScreenshot));

      expect(rowSizesOf(layout), [4]);
      expect(layout.rows.single.first.aspectRatio, 1);
    });

    test('Ba ảnh dọc → vẫn giữ tỉ lệ gốc', () {
      final layout = layoutOf(List.filled(3, phoneScreenshot));

      expect(rowSizesOf(layout), [3]);
      expect(
        layout.rows.single.first.aspectRatio,
        closeTo(phoneScreenshot, 0.001),
      );
    });

    test('Bốn ảnh dọc đi cùng ảnh ngang → lưới vuông rộng bằng hàng kia', () {
      final layout = layoutOf([
        desktopScreenshot,
        ...List.filled(4, phoneScreenshot),
      ]);

      expect(rowSizesOf(layout), [1, 4]);
      expect(usedWidthOf(layout.rows[0]), closeTo(width, 0.01));
      expect(usedWidthOf(layout.rows[1]), closeTo(width, 0.01));
    });

    test('Màn hẹp → ô co theo bề ngang, không tràn', () {
      final layout = computeAlbumLayout(
        aspectRatios: List.filled(4, phoneScreenshot),
        width: 260,
      );

      expect(usedWidthOf(layout.rows.single), closeTo(260, 0.01));
    });
  });

  group('Giữ tỉ lệ gốc', () {
    test('Ảnh cùng hàng cao bằng nhau và lấp kín bề ngang cụm', () {
      final row = layoutOf([photo, desktopScreenshot]).rows.single;

      expect(row[0].height, closeTo(row[1].height, 0.01));
      expect(usedWidthOf(row), closeTo(width, 0.01));
      expect(row[0].aspectRatio, closeTo(photo, 0.001));
      expect(row[1].aspectRatio, closeTo(desktopScreenshot, 0.001));
    });

    test('Ảnh dọc đứng một mình → hẹp lại chứ không bị cắt', () {
      final tile = layoutOf([phoneScreenshot, tableStrip]).rows.first.single;

      expect(tile.width, lessThan(width));
      expect(tile.aspectRatio, closeTo(phoneScreenshot, 0.001));
    });

    test('Ảnh dài như dải băng → giữ một chiều cao tối thiểu để còn bấm', () {
      final tile = layoutOf([20, 20]).rows.first.single;

      expect(tile.width, width);
      expect(tile.height, greaterThan(width / 20));
    });

    test('Ảnh thiếu metadata kích thước → coi như ảnh vuông', () {
      final row = layoutOf([null, null]).rows.single;

      expect(row.first.aspectRatio, closeTo(1, 0.001));
    });
  });

  group('Chiều cao cả cụm', () {
    test('Cộng đủ chiều cao từng hàng và khe giữa các hàng', () {
      final layout = layoutOf([2.0, 1.4, 1.83, 1.6]);
      final rowHeights = layout.rows.fold(
        0.0,
        (sum, row) => sum + row.first.height,
      );

      expect(layout.height, closeTo(rowHeights + gap * 2, 0.01));
    });

    test('Cụm rỗng → không có hàng nào, cao 0', () {
      expect(layoutOf([]).rows, isEmpty);
      expect(layoutOf([]).height, 0);
    });
  });
}
