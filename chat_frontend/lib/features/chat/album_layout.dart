import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Khe giữa hai ảnh trong cụm (đừng nhầm với `kAlbumGap` — khoảng thời gian
/// tối đa giữa hai tin để được gộp cụm).
const double kAlbumTileGap = 2;

/// Số ảnh tối đa trên một hàng, theo Zalo.
const int kAlbumMaxImagesPerRow = 4;

/// Từ chừng này ảnh dọc liền nhau trở lên thì xếp ô vuông: giữ nguyên tỉ lệ thì
/// một lượt gửi ảnh chụp điện thoại dài hơn cả màn hình.
const int kAlbumMinPortraitsForSquares = 4;

/// Cạnh ô vuông tối đa khi cả cụm là ảnh dọc — đủ nhận ra ảnh mà vẫn gọn.
const double kAlbumMaxSquareTile = 90;

/// Hàng thấp hơn mốc này (theo bề ngang cụm) thì ảnh chỉ còn là một dải mỏng,
/// nên ảnh kế tiếp xuống hàng mới. Mốc 0.3 khớp các cụm ảnh chụp từ Zalo PC.
const double _minSharedRowHeightFactor = 0.3;

/// Trần chiều cao một hàng: vừa đủ để hai ảnh chụp điện thoại đứng cạnh nhau
/// lấp kín bề ngang; ảnh dọc đứng một mình thì hẹp lại chứ không bị cắt.
const double _maxRowHeightFactor = 1.1;

/// Sàn chiều cao một hàng: ảnh dài như dải băng mà giữ đúng tỉ lệ thì mỏng tới
/// mức không bấm trúng, nên chấp nhận cắt bớt hai đầu.
const double _minRowHeightFactor = 0.15;

/// Tỉ lệ dùng khi ảnh thiếu metadata kích thước.
const double _fallbackAspectRatio = 1.0;

@immutable
class AlbumLayout {
  const AlbumLayout({required this.rows, required this.height});

  /// Khung của từng ảnh, theo hàng từ trên xuống; ảnh cùng hàng cao bằng nhau.
  final List<List<Size>> rows;

  /// Chiều cao cả cụm, đã tính cả khe giữa các hàng.
  final double height;
}

/// Xếp ảnh của một cụm theo dáng ảnh, kiểu Zalo, giữ nguyên thứ tự gửi:
///
/// - Ảnh giữ đúng tỉ lệ gốc; các ảnh liền nhau đứng chung hàng (cùng chiều cao,
///   bề ngang theo tỉ lệ) chừng nào hàng còn đủ cao để nhìn rõ. Ảnh chụp màn
///   hình máy tính rất ngang vì thế thường chiếm trọn một hàng.
/// - Từ [kAlbumMinPortraitsForSquares] ảnh dọc liền nhau thì thành lưới ô vuông,
///   [kAlbumMaxImagesPerRow] ảnh một hàng, ảnh bị cắt bớt cho vừa ô.
AlbumLayout computeAlbumLayout({
  required List<double?> aspectRatios,
  required double width,
  double gap = kAlbumTileGap,
}) {
  final aspects = [
    for (final ratio in aspectRatios)
      (ratio == null || ratio <= 0) ? _fallbackAspectRatio : ratio,
  ];

  final rows = <List<Size>>[];
  var pending = <double>[];
  void flushPending() {
    rows.addAll(_layoutByAspect(pending, width: width, gap: gap));
    pending = [];
  }

  for (var start = 0; start < aspects.length;) {
    final portraits = _portraitRunLength(aspects, start);
    if (portraits < kAlbumMinPortraitsForSquares) {
      final end = start + math.max<int>(1, portraits);
      pending.addAll(aspects.sublist(start, end));
      start = end;
      continue;
    }
    flushPending();
    rows.addAll(
      _layoutSquares(
        portraits,
        width: width,
        gap: gap,
        // Đứng chung cụm với ảnh ngang thì lưới phải rộng bằng các hàng kia.
        maxTile: portraits == aspects.length
            ? kAlbumMaxSquareTile
            : double.infinity,
      ),
    );
    start += portraits;
  }
  flushPending();

  return AlbumLayout(rows: rows, height: _totalHeight(rows, gap));
}

/// Số ảnh dọc liên tiếp tính từ [start].
int _portraitRunLength(List<double> aspects, int start) {
  var end = start;
  while (end < aspects.length && aspects[end] < 1) {
    end++;
  }
  return end - start;
}

List<List<Size>> _layoutSquares(
  int imageCount, {
  required double width,
  required double gap,
  required double maxTile,
}) {
  const columns = kAlbumMaxImagesPerRow;
  final tile = math.min((width - gap * (columns - 1)) / columns, maxTile);
  return [
    for (var start = 0; start < imageCount; start += columns)
      List.filled(math.min(columns, imageCount - start), Size.square(tile)),
  ];
}

/// Dồn ảnh vào từng hàng cho tới khi thêm một ảnh nữa là hàng quá mỏng.
List<List<Size>> _layoutByAspect(
  List<double> aspects, {
  required double width,
  required double gap,
}) {
  final minSharedHeight = width * _minSharedRowHeightFactor;
  final rows = <List<double>>[];
  for (final aspect in aspects) {
    if (rows.isNotEmpty && rows.last.length < kAlbumMaxImagesPerRow) {
      final candidate = [...rows.last, aspect];
      if (_rowHeight(candidate, width: width, gap: gap) >= minSharedHeight) {
        rows.last = candidate;
        continue;
      }
    }
    rows.add([aspect]);
  }
  return [for (final row in rows) _sizeRow(row, width: width, gap: gap)];
}

/// Chiều cao để các ảnh giữ đúng tỉ lệ và cùng nhau lấp kín bề ngang.
double _rowHeight(
  List<double> aspects, {
  required double width,
  required double gap,
}) =>
    (width - gap * (aspects.length - 1)) /
    aspects.reduce((sum, aspect) => sum + aspect);

List<Size> _sizeRow(
  List<double> aspects, {
  required double width,
  required double gap,
}) {
  final height = _rowHeight(
    aspects,
    width: width,
    gap: gap,
  ).clamp(width * _minRowHeightFactor, width * _maxRowHeightFactor);
  return [
    for (final aspect in aspects)
      Size(math.min(height * aspect, width), height),
  ];
}

double _totalHeight(List<List<Size>> rows, double gap) {
  if (rows.isEmpty) return 0;
  final rowHeights = rows.fold(0.0, (sum, row) => sum + row.first.height);
  return rowHeights + gap * (rows.length - 1);
}
