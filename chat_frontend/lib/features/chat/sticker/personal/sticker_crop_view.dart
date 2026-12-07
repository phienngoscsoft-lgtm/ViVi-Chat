import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'sticker_crop_rect.dart';

/// Feature 039 — Ảnh xem trước + khung cắt kéo được (FR-006).
///
/// Kéo thân khung để dời, kéo 4 góc để đổi cỡ. Mọi ràng buộc (trong ảnh, tỉ lệ
/// ≤ 4:1, cạnh tối thiểu) nằm ở [StickerCropRect]; widget chỉ đổi toạ độ màn
/// hình ↔ toạ độ ảnh.
class StickerCropView extends StatelessWidget {
  const StickerCropView({
    super.key,
    required this.image,
    required this.crop,
    required this.onChanged,
  });

  final ui.Image image;
  final StickerCropRect crop;
  final ValueChanged<StickerCropRect> onChanged;

  /// Vùng chạm của núm góc — đủ cho ngón tay trên điện thoại.
  static const double _handleHitExtent = 36;
  static const double _handleDotRadius = 7;
  static const double _borderWidth = 2;

  /// Nền ngoài khung tối đi để thấy rõ phần sẽ thành sticker.
  static const Color _outsideShade = Color(0x99000000);
  static const Color _frameColor = Colors.white;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final imageSize = Size(image.width.toDouble(), image.height.toDouble());
        // Chừa nửa núm ở mỗi phía: núm ở góc ảnh phải nằm trọn trong vùng nhận
        // chạm, không thì chỉ một phần tư núm bấm được.
        const margin = _handleHitExtent / 2;
        final available = Size(
          (constraints.maxWidth - 2 * margin).clamp(1.0, double.infinity),
          (constraints.maxHeight - 2 * margin).clamp(1.0, double.infinity),
        );
        final fitted = applyBoxFit(
          BoxFit.contain,
          imageSize,
          available,
        ).destination;
        final scale = fitted.width / imageSize.width;
        final frame = Rect.fromLTWH(
          margin + crop.left * scale,
          margin + crop.top * scale,
          crop.width * scale,
          crop.height * scale,
        );

        return Center(
          child: SizedBox(
            width: fitted.width + 2 * margin,
            height: fitted.height + 2 * margin,
            child: Stack(
              children: [
                Positioned(
                  left: margin,
                  top: margin,
                  width: fitted.width,
                  height: fitted.height,
                  child: RawImage(image: image, fit: BoxFit.fill),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _CropFramePainter(
                        imageRect: Rect.fromLTWH(
                          margin,
                          margin,
                          fitted.width,
                          fitted.height,
                        ),
                        frame: frame,
                      ),
                    ),
                  ),
                ),
                Positioned.fromRect(
                  rect: frame,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.move,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanUpdate: (details) => onChanged(
                        crop.moveBy(details.delta / scale, imageSize),
                      ),
                    ),
                  ),
                ),
                for (final corner in StickerCropCorner.values)
                  _buildHandle(corner, frame, scale, imageSize),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHandle(
    StickerCropCorner corner,
    Rect frame,
    double scale,
    Size imageSize,
  ) {
    final center = switch (corner) {
      StickerCropCorner.topLeft => frame.topLeft,
      StickerCropCorner.topRight => frame.topRight,
      StickerCropCorner.bottomLeft => frame.bottomLeft,
      StickerCropCorner.bottomRight => frame.bottomRight,
    };
    final cursor = switch (corner) {
      StickerCropCorner.topLeft ||
      StickerCropCorner.bottomRight => SystemMouseCursors.resizeUpLeftDownRight,
      StickerCropCorner.topRight ||
      StickerCropCorner.bottomLeft => SystemMouseCursors.resizeUpRightDownLeft,
    };
    return Positioned(
      left: center.dx - _handleHitExtent / 2,
      top: center.dy - _handleHitExtent / 2,
      width: _handleHitExtent,
      height: _handleHitExtent,
      child: MouseRegion(
        cursor: cursor,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (details) => onChanged(
            crop.resizeCorner(corner, details.delta / scale, imageSize),
          ),
          child: Center(
            child: Container(
              width: _handleDotRadius * 2,
              height: _handleDotRadius * 2,
              decoration: BoxDecoration(
                color: _frameColor,
                shape: BoxShape.circle,
                boxShadow: const [
                  BoxShadow(color: Colors.black38, blurRadius: 3),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CropFramePainter extends CustomPainter {
  _CropFramePainter({required this.imageRect, required this.frame});

  final Rect imageRect;
  final Rect frame;

  @override
  void paint(Canvas canvas, Size size) {
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(imageRect)
      ..addRect(frame);
    canvas.drawPath(outside, Paint()..color = StickerCropView._outsideShade);
    canvas.drawRect(
      frame,
      Paint()
        ..color = StickerCropView._frameColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = StickerCropView._borderWidth,
    );
  }

  @override
  bool shouldRepaint(_CropFramePainter oldDelegate) =>
      oldDelegate.frame != frame || oldDelegate.imageRect != imageRect;
}
