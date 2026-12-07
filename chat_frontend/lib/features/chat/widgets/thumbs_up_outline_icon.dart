import 'package:flutter/material.dart';

/// 👍 dạng **nét viền, đơn sắc** — dùng cho các nút "thả nhanh một lượt thích".
///
/// Nguồn: [Bootstrap Icons](https://icons.getbootstrap.com) — `hand-thumbs-up`,
/// giấy phép MIT. Bàn tay bo tròn, có đường ngăn giữa các ngón; bản Material
/// Symbols dùng trước đó ngón cái nhọn và nắm tay là một khối trơn nên nhìn
/// khô cứng.
///
/// Đường viền được nướng thẳng vào [Path] trong hệ toạ độ 24×24. Vẽ bằng
/// `Path` chứ không phải ảnh nên sắc ở mọi cỡ và mọi mật độ điểm ảnh — bản
/// trước rasterize ra PNG 96×96 rồi thu về 17px nên nét mảnh bị nhoè.
class ThumbsUpOutlineIcon extends StatelessWidget {
  const ThumbsUpOutlineIcon({
    super.key,
    required this.size,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _ThumbsUpPainter(color)),
    );
  }
}

class _ThumbsUpPainter extends CustomPainter {
  const _ThumbsUpPainter(this.color);

  final Color color;

  /// Cạnh của hệ toạ độ mà [_outline] được vẽ trong đó.
  static const double _designSize = 24;

  /// Đường viền 👍 — toạ độ lấy từ SVG gốc của Bootstrap Icons (viewBox 16×16),
  /// đã căn giữa và co cho phần mực cao 22/24 khung — bằng đúng tỉ lệ của bản
  /// mẫu đã chốt, tức trong nút tròn 26px bàn tay cao ~15.6px.
  static final Path _outline = Path()
    ..moveTo(12.80, 1.33)
    ..cubicTo(11.48, 1.00, 10.25, 2.00, 10.16, 3.29)
    ..cubicTo(10.07, 4.75, 9.85, 6.08, 9.57, 6.87)
    ..cubicTo(9.40, 7.37, 8.91, 8.27, 8.14, 9.14)
    ..cubicTo(7.37, 10.00, 6.36, 10.77, 5.19, 11.09)
    ..cubicTo(4.26, 11.34, 3.31, 12.15, 3.31, 13.32)
    ..lineTo(3.31, 18.85)
    ..cubicTo(3.31, 20.02, 4.26, 20.88, 5.32, 20.99)
    ..cubicTo(6.79, 21.15, 7.48, 21.56, 8.17, 21.99)
    ..lineTo(8.24, 22.03)
    ..cubicTo(8.62, 22.26, 9.04, 22.51, 9.58, 22.70)
    ..cubicTo(10.13, 22.89, 10.77, 23.00, 11.61, 23.00)
    ..lineTo(16.45, 23.00)
    ..cubicTo(17.74, 23.00, 18.66, 22.34, 19.12, 21.53)
    ..cubicTo(19.34, 21.15, 19.47, 20.71, 19.47, 20.27)
    ..cubicTo(19.47, 20.06, 19.44, 19.84, 19.37, 19.63)
    ..cubicTo(19.64, 19.26, 19.89, 18.83, 20.04, 18.38)
    ..cubicTo(20.19, 17.92, 20.28, 17.33, 20.05, 16.79)
    ..cubicTo(20.14, 16.61, 20.21, 16.42, 20.27, 16.24)
    ..cubicTo(20.37, 15.86, 20.42, 15.45, 20.42, 15.05)
    ..cubicTo(20.42, 14.65, 20.37, 14.24, 20.27, 13.87)
    ..cubicTo(20.22, 13.69, 20.15, 13.53, 20.07, 13.37)
    ..cubicTo(20.57, 12.67, 20.69, 11.77, 20.40, 10.97)
    ..cubicTo(20.11, 10.15, 19.46, 9.45, 18.74, 9.21)
    ..cubicTo(17.57, 8.82, 16.25, 8.83, 15.26, 8.92)
    ..cubicTo(15.06, 8.94, 14.85, 8.96, 14.65, 8.99)
    ..cubicTo(15.13, 6.93, 15.10, 4.79, 14.56, 2.75)
    ..cubicTo(14.37, 2.09, 13.84, 1.58, 13.16, 1.42)
    ..close()
    ..moveTo(16.45, 21.62)
    ..lineTo(11.61, 21.62)
    ..cubicTo(10.90, 21.62, 10.42, 21.52, 10.03, 21.39)
    ..cubicTo(9.64, 21.26, 9.33, 21.08, 8.96, 20.85)
    ..lineTo(8.90, 20.82)
    ..cubicTo(8.14, 20.35, 7.25, 19.81, 5.46, 19.62)
    ..cubicTo(5.00, 19.57, 4.70, 19.21, 4.70, 18.86)
    ..lineTo(4.70, 13.32)
    ..cubicTo(4.70, 12.97, 5.01, 12.57, 5.55, 12.42)
    ..cubicTo(7.07, 12.01, 8.29, 11.05, 9.17, 10.06)
    ..cubicTo(10.04, 9.08, 10.64, 8.02, 10.88, 7.33)
    ..cubicTo(11.21, 6.36, 11.44, 4.88, 11.54, 3.39)
    ..cubicTo(11.58, 2.89, 12.04, 2.57, 12.47, 2.67)
    ..lineTo(12.83, 2.76)
    ..cubicTo(13.05, 2.82, 13.19, 2.96, 13.23, 3.12)
    ..cubicTo(13.79, 5.27, 13.72, 7.54, 13.03, 9.65)
    ..cubicTo(12.95, 9.89, 13.00, 10.15, 13.17, 10.34)
    ..cubicTo(13.35, 10.52, 13.60, 10.60, 13.85, 10.54)
    ..lineTo(13.85, 10.54)
    ..lineTo(13.87, 10.53)
    ..lineTo(13.95, 10.51)
    ..cubicTo(14.43, 10.41, 14.90, 10.34, 15.39, 10.30)
    ..cubicTo(16.30, 10.21, 17.40, 10.22, 18.30, 10.52)
    ..cubicTo(18.54, 10.60, 18.92, 10.94, 19.09, 11.42)
    ..cubicTo(19.24, 11.85, 19.21, 12.35, 18.72, 12.83)
    ..lineTo(18.23, 13.32)
    ..lineTo(18.72, 13.81)
    ..cubicTo(18.78, 13.87, 18.87, 14.01, 18.94, 14.25)
    ..cubicTo(19.00, 14.48, 19.04, 14.76, 19.04, 15.05)
    ..cubicTo(19.04, 15.34, 19.00, 15.62, 18.94, 15.86)
    ..cubicTo(18.87, 16.10, 18.78, 16.23, 18.72, 16.29)
    ..lineTo(18.23, 16.78)
    ..lineTo(18.72, 17.27)
    ..cubicTo(18.79, 17.33, 18.87, 17.51, 18.73, 17.94)
    ..cubicTo(18.58, 18.36, 18.34, 18.74, 18.03, 19.06)
    ..lineTo(17.54, 19.54)
    ..lineTo(18.03, 20.03)
    ..cubicTo(18.04, 20.04, 18.09, 20.10, 18.09, 20.27)
    ..cubicTo(18.08, 20.47, 18.02, 20.67, 17.92, 20.84)
    ..cubicTo(17.69, 21.24, 17.23, 21.62, 16.45, 21.62)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / _designSize;
    canvas.save();
    canvas.scale(scale);
    canvas.drawPath(_outline, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ThumbsUpPainter oldDelegate) =>
      oldDelegate.color != color;
}
