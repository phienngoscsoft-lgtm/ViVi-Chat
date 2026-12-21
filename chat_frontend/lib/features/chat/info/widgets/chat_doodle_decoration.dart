import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Nền mặc định của khung chat: nền xám ấm phủ một lớp hình vẽ nét mảnh mờ
/// (cùng cảm giác nền mặc định của Viber, nhưng là bộ hình riêng của ViVi
/// ghép từ biểu tượng Phosphor — không chép hoạ tiết của Viber).
class ChatDoodleDecoration extends Decoration {
  const ChatDoodleDecoration({
    required this.backgroundColor,
    required this.doodleColor,
  });

  final Color backgroundColor;
  final Color doodleColor;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _ChatDoodlePainter(this, onChanged);

  @override
  bool operator ==(Object other) =>
      other is ChatDoodleDecoration &&
      other.backgroundColor == backgroundColor &&
      other.doodleColor == doodleColor;

  @override
  int get hashCode => Object.hash(backgroundColor, doodleColor);
}

class _ChatDoodlePainter extends BoxPainter {
  _ChatDoodlePainter(this._decoration, VoidCallback? onChanged)
    : super(onChanged) {
    // Phông biểu tượng có thể nạp xong sau lần vẽ đầu: khi đó vẽ lại để các ô
    // không kẹt ở dạng ký tự thay thế.
    PaintingBinding.instance.systemFonts.addListener(_onFontsChanged);
  }

  final ChatDoodleDecoration _decoration;
  final Map<int, TextPainter> _glyphs = {};

  /// Bộ hình vẽ — chủ đề đời thường, vui vẻ.
  static const List<IconData> _icons = [
    PhosphorIconsLight.chatCircle,
    PhosphorIconsLight.heart,
    PhosphorIconsLight.coffee,
    PhosphorIconsLight.musicNote,
    PhosphorIconsLight.camera,
    PhosphorIconsLight.sun,
    PhosphorIconsLight.cloud,
    PhosphorIconsLight.gift,
    PhosphorIconsLight.rocket,
    PhosphorIconsLight.airplane,
    PhosphorIconsLight.bicycle,
    PhosphorIconsLight.flower,
    PhosphorIconsLight.cake,
    PhosphorIconsLight.balloon,
    PhosphorIconsLight.leaf,
    PhosphorIconsLight.moon,
    PhosphorIconsLight.smiley,
    PhosphorIconsLight.book,
    PhosphorIconsLight.pizza,
    PhosphorIconsLight.umbrella,
    PhosphorIconsLight.paperPlane,
    PhosphorIconsLight.headphones,
    PhosphorIconsLight.guitar,
    PhosphorIconsLight.soccerBall,
    PhosphorIconsLight.iceCream,
    PhosphorIconsLight.cat,
    PhosphorIconsLight.tree,
    PhosphorIconsLight.sparkle,
    PhosphorIconsLight.planet,
    PhosphorIconsLight.crown,
    PhosphorIconsLight.puzzlePiece,
    PhosphorIconsLight.gameController,
  ];

  /// Khoảng cách lưới và cỡ hình (px logic).
  static const double _cell = 44;
  static const double _minSize = 18;
  static const double _sizeRange = 8;

  void _onFontsChanged() {
    for (final glyph in _glyphs.values) {
      glyph.dispose();
    }
    _glyphs.clear();
    onChanged?.call();
  }

  TextPainter _glyph(int iconIndex, double size) {
    final key = iconIndex * 100 + size.round();
    return _glyphs.putIfAbsent(key, () {
      final icon = _icons[iconIndex];
      return TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: size,
            color: _decoration.doodleColor,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    });
  }

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null || size.isEmpty) return;
    final rect = offset & size;
    canvas.drawRect(rect, Paint()..color = _decoration.backgroundColor);
    canvas.save();
    canvas.clipRect(rect);
    final columns = (size.width / _cell).ceil() + 1;
    final rows = (size.height / _cell).ceil() + 1;
    for (var row = 0; row < rows; row++) {
      for (var column = 0; column < columns; column++) {
        _paintCell(canvas, rect.topLeft, row, column);
      }
    }
    canvas.restore();
  }

  /// Mỗi ô một hình, chọn và xoay theo hàm băm cố định của toạ độ ô — mẫu
  /// không đổi giữa các lần vẽ nên không "nhảy" khi cuộn hay đổi cỡ cửa sổ.
  void _paintCell(Canvas canvas, Offset origin, int row, int column) {
    final hash = _hash(row, column);
    final iconIndex = hash % _icons.length;
    final glyphSize = _minSize + (hash >> 5) % _sizeRange;
    final angle = (((hash >> 9) % 60) - 30) * math.pi / 180;
    final jitterX = ((hash >> 15) % 14) - 7.0;
    final jitterY = ((hash >> 19) % 14) - 7.0;
    // Hàng lẻ lệch nửa ô để mẫu không thành lưới thẳng hàng.
    final shift = row.isOdd ? _cell / 2 : 0.0;
    final center =
        origin +
        Offset(column * _cell + shift + jitterX, row * _cell + jitterY);
    final glyph = _glyph(iconIndex, glyphSize.toDouble());
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    glyph.paint(canvas, Offset(-glyph.width / 2, -glyph.height / 2));
    canvas.restore();
  }

  static int _hash(int row, int column) {
    var value = row * 73856093 ^ column * 19349663;
    value = (value ^ (value >> 13)) * 1274126177;
    return (value ^ (value >> 16)) & 0x7fffffff;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_onFontsChanged);
    for (final glyph in _glyphs.values) {
      glyph.dispose();
    }
    _glyphs.clear();
    super.dispose();
  }
}
