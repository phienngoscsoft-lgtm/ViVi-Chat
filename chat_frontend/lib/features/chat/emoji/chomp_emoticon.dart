/// Emoticon `:v` — mặt tròn vàng há miệng đớp, cách chat Việt (Zalo) vẽ `:v`.
/// Unicode không có emoji tương đương nên app tự vẽ. Quy tắc chữ thuần (mẫu
/// nhận diện, emoji thay thế cho thông báo) nằm ở `core/text/chomp_emoticon_text.dart`.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/text/chomp_emoticon_text.dart';

export '../../../core/text/chomp_emoticon_text.dart';

/// Cạnh biểu tượng so với cỡ chữ xung quanh — xấp xỉ khung một emoji font.
const double _iconToFontSizeRatio = 1.2;

/// Cỡ chữ khi style không khai báo — mặc định của Flutter.
const double _fallbackFontSize = 14;

/// Biểu tượng `:v` nằm cùng dòng chữ, to theo cỡ chữ của [style].
WidgetSpan chompEmoticonSpan(TextStyle style) {
  final fontSize = style.fontSize ?? _fallbackFontSize;
  return WidgetSpan(
    alignment: PlaceholderAlignment.middle,
    child: ChompEmoticon(size: fontSize * _iconToFontSizeRatio),
  );
}

/// Tách [text] thành chữ thường + biểu tượng `:v` tại mỗi chỗ khớp [token].
List<InlineSpan> splitChompEmoticons(
  String text, {
  required TextStyle style,
  required Pattern token,
}) {
  final spans = <InlineSpan>[];
  var lastEnd = 0;
  for (final match in token.allMatches(text)) {
    if (match.start > lastEnd) {
      spans.add(
        TextSpan(text: text.substring(lastEnd, match.start), style: style),
      );
    }
    spans.add(chompEmoticonSpan(style));
    lastEnd = match.end;
  }
  if (lastEnd < text.length) {
    spans.add(TextSpan(text: text.substring(lastEnd), style: style));
  }
  return spans;
}

class ChompEmoticon extends StatelessWidget {
  const ChompEmoticon({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const CustomPaint(painter: _ChompFacePainter()),
          // Chữ `:v` trong suốt phủ kín biểu tượng: bôi đen trong bong bóng
          // rồi Ctrl/⌘+C sẽ chép ra `:v` (vùng chọn của Flutter bỏ qua chính
          // WidgetSpan), và trình đọc màn hình có chữ để đọc.
          const FittedBox(
            fit: BoxFit.fill,
            child: Text(
              chompEmoticonText,
              style: TextStyle(color: Colors.transparent),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChompFacePainter extends CustomPainter {
  const _ChompFacePainter();

  // Mọi vị trí/kích thước dưới đây tính theo bán kính mặt (1.0 = bán kính),
  // gốc ở tâm mặt, trục y hướng xuống — đo từ hình mẫu người dùng gửi.

  static const double _faceRadiusRatio = 0.46;
  static const double _outlineWidth = 0.035;

  /// Góc trong của miệng nằm lệch trái-xuống so với tâm mặt, nên miệng ăn sâu
  /// và hàm dưới to hơn hàm trên — mặt như đang ngửa lên cười há to.
  static const Offset _mouthCorner = Offset(-0.26, 0.38);

  /// Hai chỗ miệng chạm vành mặt (độ, 0° = hướng sang phải, dương = xuống).
  /// Không đối xứng: mép trên chéo lên ~35°, mép dưới gần như nằm ngang.
  static const double _upperLipRimDegrees = -25.5;
  static const double _lowerLipRimDegrees = 32;

  /// Hai mắt xếp chéo, song song mép môi trên: mắt trái ngang tâm mặt, mắt
  /// phải ở trên lệch phải.
  static const List<Offset> _eyeCenters = [
    Offset(-0.43, -0.02),
    Offset(0.16, -0.42),
  ];
  static const double _eyeRadius = 0.165;
  static const double _eyeHaloWidth = 0.04;

  /// Chấm sáng nằm sát mép phải con ngươi (phía mặt hướng tới), tính theo
  /// bán kính mắt.
  static const Offset _glintCenterInEye = Offset(0.58, -0.1);
  static const double _glintRadiusInEye = 0.36;

  static const Color _highlight = Color(0xFFFBF4B0);
  static const Color _body = Color(0xFFF6D45D);
  static const Color _shade = Color(0xFFF4B642);
  static const Color _outline = Color(0xFFC98E3E);
  static const Color _eyeHalo = Color(0xFFFDFAC6);
  static const Color _iris = Color(0xFF542A1D);
  static const Color _glint = Colors.white;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * _faceRadiusRatio;
    Offset at(Offset relative) => center + relative * radius;

    final face = _facePath(center, radius, at(_mouthCorner));
    final bounds = Rect.fromCircle(center: center, radius: radius);
    canvas.drawPath(
      face,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.4, -0.5),
          radius: 1.1,
          colors: [_highlight, _body, _shade],
          stops: [0, 0.45, 1],
        ).createShader(bounds),
    );
    canvas.drawPath(
      face,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = radius * _outlineWidth
        ..color = _outline,
    );

    for (final eyeCenter in _eyeCenters) {
      _paintEye(canvas, at(eyeCenter), radius * _eyeRadius, radius);
    }
  }

  /// Hình tròn khuyết một khe miệng: đi từ góc trong ra mép trên, vòng ngược
  /// chiều kim đồng hồ qua đỉnh–trái–đáy tới mép dưới, rồi về lại góc trong.
  Path _facePath(Offset center, double radius, Offset mouthCorner) {
    final upperRim = _degreesToRadians(_upperLipRimDegrees);
    final lowerRim = _degreesToRadians(_lowerLipRimDegrees);
    return Path()
      ..moveTo(mouthCorner.dx, mouthCorner.dy)
      ..lineTo(
        center.dx + radius * math.cos(upperRim),
        center.dy + radius * math.sin(upperRim),
      )
      ..arcTo(
        Rect.fromCircle(center: center, radius: radius),
        upperRim,
        -(2 * math.pi - (lowerRim - upperRim)),
        false,
      )
      ..close();
  }

  void _paintEye(
    Canvas canvas,
    Offset eyeCenter,
    double eyeRadius,
    double faceRadius,
  ) {
    canvas.drawCircle(
      eyeCenter,
      eyeRadius + faceRadius * _eyeHaloWidth,
      Paint()..color = _eyeHalo,
    );
    canvas.drawCircle(eyeCenter, eyeRadius, Paint()..color = _iris);
    canvas.drawCircle(
      eyeCenter + _glintCenterInEye * eyeRadius,
      eyeRadius * _glintRadiusInEye,
      Paint()..color = _glint,
    );
  }

  static double _degreesToRadians(double degrees) => degrees * math.pi / 180;

  @override
  bool shouldRepaint(_ChompFacePainter oldDelegate) => false;
}
