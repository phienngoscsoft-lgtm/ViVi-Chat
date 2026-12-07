import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Khung hiển thị của một ảnh trong cụm — luôn đúng tỉ lệ gốc của ảnh đó.
@immutable
class AlbumTileBox {
  const AlbumTileBox({required this.width, required this.height});

  final double width;
  final double height;
}

/// Một hàng của cụm: các ảnh cùng chiều cao, bề ngang chia theo tỉ lệ ảnh.
@immutable
class AlbumRowLayout {
  const AlbumRowLayout({required this.tiles, required this.height});

  final List<AlbumTileBox> tiles;
  final double height;
}

@immutable
class AlbumLayout {
  const AlbumLayout({required this.rows, required this.height});

  final List<AlbumRowLayout> rows;

  /// Chiều cao cả cụm, đã tính cả khe giữa các hàng.
  final double height;
}

/// Khe giữa hai ảnh trong cụm (đừng nhầm với `kAlbumGap` — khoảng thời gian
/// tối đa giữa hai tin để được gộp cụm).
const double kAlbumTileGap = 2;

/// Tối đa 3 ảnh một hàng — nhiều hơn thì mỗi ảnh bé tới mức không nhìn ra gì.
const int _maxImagesPerRow = 3;

/// Hàng thấp hơn mốc này (theo bề ngang cụm) thì ảnh chỉ còn là một dải mỏng,
/// nên thà bớt ảnh trên hàng đó đi.
const double _minRowHeightFactor = 0.3;

/// Ảnh dọc quá khổ mà để tự do sẽ cao hơn cả màn hình chat; chạm trần thì hàng
/// hẹp lại chứ ảnh không bị cắt.
const double _maxRowHeightFactor = 1.6;

/// Hai ảnh coi là "cùng dáng" khi tỉ lệ chênh nhau không quá mốc này — chỉ
/// những ảnh cùng dáng mới xếp chung hàng, nếu không ảnh ngang sẽ nuốt gần hết
/// bề ngang và ảnh dọc bên cạnh còn lại một vệt bé xíu.
const double _sameShapeTolerance = 0.25;

/// Tỉ lệ dùng khi ảnh thiếu metadata kích thước.
const double _fallbackAspectRatio = 1.0;

/// Xếp các ảnh của một cụm thành từng hàng kiểu Zalo: ảnh cùng dáng và đủ chỗ
/// thì đứng chung hàng (cùng chiều cao, bề ngang theo tỉ lệ từng ảnh); ảnh lẻ
/// dáng hoặc quá khổ thì chiếm trọn một hàng.
///
/// Mọi ô đều giữ ĐÚNG tỉ lệ gốc — không ảnh nào bị cắt hay kéo giãn.
AlbumLayout computeAlbumLayout({
  required List<double?> aspectRatios,
  required double width,
  double gap = kAlbumTileGap,
}) {
  if (aspectRatios.isEmpty) {
    return const AlbumLayout(rows: [], height: 0);
  }

  final aspects = [
    for (final ratio in aspectRatios)
      (ratio == null || ratio <= 0) ? _fallbackAspectRatio : ratio,
  ];

  final rows = <AlbumRowLayout>[];
  var totalHeight = 0.0;
  for (final group in _groupBySameShape(aspects)) {
    for (final rowAspects in _splitEvenly(group, width: width, gap: gap)) {
      final row = _layoutRow(rowAspects, width: width, gap: gap);
      if (rows.isNotEmpty) totalHeight += gap;
      totalHeight += row.height;
      rows.add(row);
    }
  }
  return AlbumLayout(rows: rows, height: totalHeight);
}

/// Gom các ảnh LIÊN TIẾP có tỉ lệ gần nhau — giữ nguyên thứ tự gửi.
List<List<double>> _groupBySameShape(List<double> aspects) {
  final groups = <List<double>>[];
  for (final aspect in aspects) {
    final current = groups.isEmpty ? null : groups.last;
    if (current != null && _isSameShape(current.first, aspect)) {
      current.add(aspect);
    } else {
      groups.add([aspect]);
    }
  }
  return groups;
}

bool _isSameShape(double a, double b) =>
    (a - b).abs() / math.max(a, b) <= _sameShapeTolerance;

/// Chia một nhóm ảnh cùng dáng thành các hàng có số ảnh chênh nhau tối đa 1 —
/// chia đều nhìn cân hơn hẳn kiểu nhồi đầy hàng trên rồi bỏ một ảnh to lạc
/// lõng ở hàng cuối.
List<List<double>> _splitEvenly(
  List<double> group, {
  required double width,
  required double gap,
}) {
  final perRow = _imagesPerRowFor(group, width: width, gap: gap);
  final rowCount = (group.length / perRow).ceil();
  final base = group.length ~/ rowCount;
  final remainder = group.length % rowCount;

  final rows = <List<double>>[];
  var start = 0;
  for (var i = 0; i < rowCount; i++) {
    final size = base + (i < remainder ? 1 : 0);
    rows.add(group.sublist(start, start + size));
    start += size;
  }
  return rows;
}

/// Số ảnh tối đa một hàng của nhóm này chịu được trước khi hàng mỏng quá mức.
int _imagesPerRowFor(
  List<double> group, {
  required double width,
  required double gap,
}) {
  final minHeight = width * _minRowHeightFactor;
  var fit = 1;
  for (var count = 2; count <= _maxImagesPerRow; count++) {
    final sample = group.take(count);
    if (sample.length < count) break;
    if (_rowHeight(sample.toList(), width: width, gap: gap) < minHeight) break;
    fit = count;
  }
  return fit;
}

double _rowHeight(
  List<double> aspects, {
  required double width,
  required double gap,
}) {
  final content = width - gap * (aspects.length - 1);
  return content / aspects.reduce((sum, aspect) => sum + aspect);
}

AlbumRowLayout _layoutRow(
  List<double> aspects, {
  required double width,
  required double gap,
}) {
  final height = math.min(
    _rowHeight(aspects, width: width, gap: gap),
    width * _maxRowHeightFactor,
  );
  return AlbumRowLayout(
    tiles: [
      for (final aspect in aspects)
        AlbumTileBox(width: height * aspect, height: height),
    ],
    height: height,
  );
}
