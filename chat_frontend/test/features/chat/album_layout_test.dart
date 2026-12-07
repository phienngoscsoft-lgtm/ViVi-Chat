import 'package:chat_frontend/features/chat/album_layout.dart';
import 'package:flutter_test/flutter_test.dart';

/// Quy tắc xếp ảnh trong một cụm (kiểu Zalo): ảnh cùng dáng đứng chung hàng,
/// mọi ô giữ đúng tỉ lệ gốc nên không ảnh nào bị cắt.
void main() {
  const width = 320.0;
  const gap = kAlbumTileGap;

  /// Tỉ lệ w/h của vài dáng ảnh hay gặp.
  const landscape = 4 / 3; // ảnh chụp ngang
  const portraitScreenshot = 1080 / 2340; // ảnh chụp màn hình điện thoại
  const square = 1.0;

  List<int> rowSizesOf(AlbumLayout layout) => [
    for (final row in layout.rows) row.tiles.length,
  ];

  group('Xếp hàng', () {
    test('Hai ảnh ngang cùng dáng → đứng chung một hàng', () {
      final layout = computeAlbumLayout(
        aspectRatios: const [landscape, landscape],
        width: width,
      );

      expect(rowSizesOf(layout), [2]);
    });

    test('Ảnh ngang nhiều quá → cắt hàng để ảnh không mỏng như dải băng', () {
      // 3 ảnh ngang trên một hàng chỉ còn cao ~79px trong khung 320px.
      final layout = computeAlbumLayout(
        aspectRatios: const [landscape, landscape, landscape],
        width: width,
      );

      expect(rowSizesOf(layout), [2, 1]);
    });

    test('Ảnh chụp màn hình dọc → ba ảnh vẫn đủ cao để chung một hàng', () {
      final layout = computeAlbumLayout(
        aspectRatios: const [
          portraitScreenshot,
          portraitScreenshot,
          portraitScreenshot,
        ],
        width: width,
      );

      expect(rowSizesOf(layout), [3]);
    });

    test('Bốn ảnh cùng dáng → chia đều 2+2, không để một ảnh lạc lõng', () {
      final layout = computeAlbumLayout(
        aspectRatios: const [square, square, square, square],
        width: width,
      );

      expect(rowSizesOf(layout), [2, 2]);
    });

    test('Ảnh lệch dáng → tách sang hàng riêng, giữ nguyên thứ tự gửi', () {
      // Ảnh ngang đứng cạnh ảnh dọc thì ảnh dọc chỉ còn một vệt bé xíu.
      final layout = computeAlbumLayout(
        aspectRatios: const [landscape, portraitScreenshot],
        width: width,
      );

      expect(rowSizesOf(layout), [1, 1]);
    });
  });

  group('Kích thước ô', () {
    test('Ảnh trên cùng hàng có cùng chiều cao và lấp kín bề ngang cụm', () {
      final layout = computeAlbumLayout(
        aspectRatios: const [landscape, landscape],
        width: width,
      );
      final row = layout.rows.single;

      expect(row.tiles[0].height, closeTo(row.tiles[1].height, 0.01));
      final used = row.tiles[0].width + gap + row.tiles[1].width;
      expect(used, closeTo(width, 0.01));
    });

    test('Mỗi ô giữ đúng tỉ lệ ảnh gốc — không ô nào bị cắt', () {
      final layout = computeAlbumLayout(
        aspectRatios: const [landscape, square],
        width: width,
      );
      final tiles = [for (final row in layout.rows) ...row.tiles];

      expect(tiles[0].width / tiles[0].height, closeTo(landscape, 0.01));
      expect(tiles[1].width / tiles[1].height, closeTo(square, 0.01));
    });

    test('Ảnh dọc đứng một mình → hẹp lại cho vừa trần cao, không bị cắt', () {
      final layout = computeAlbumLayout(
        aspectRatios: const [portraitScreenshot],
        width: width,
      );
      final tile = layout.rows.single.tiles.single;

      expect(tile.height, closeTo(width * 1.6, 0.01));
      expect(tile.width, lessThan(width));
      expect(tile.width / tile.height, closeTo(portraitScreenshot, 0.01));
    });

    test('Ảnh thiếu metadata kích thước → coi như ảnh vuông', () {
      final layout = computeAlbumLayout(
        aspectRatios: const [null],
        width: width,
      );
      final tile = layout.rows.single.tiles.single;

      expect(tile.width, closeTo(tile.height, 0.01));
    });
  });

  group('Chiều cao cả cụm', () {
    test('Cộng đủ chiều cao từng hàng và khe giữa các hàng', () {
      final layout = computeAlbumLayout(
        aspectRatios: const [landscape, landscape, landscape],
        width: width,
      );

      final expected = layout.rows[0].height + gap + layout.rows[1].height;
      expect(layout.height, closeTo(expected, 0.01));
    });

    test('Cụm rỗng → không có hàng nào, cao 0', () {
      final layout = computeAlbumLayout(aspectRatios: const [], width: width);

      expect(layout.rows, isEmpty);
      expect(layout.height, 0);
    });
  });
}
