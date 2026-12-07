import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import 'flow_header.dart';

/// Vùng người dùng đã chọn trên khung cắt — đủ để dựng lại đúng vùng đó ở độ
/// phân giải đầu ra bằng [renderCroppedImage].
class CropSelection {
  const CropSelection({
    required this.zoom,
    required this.offset,
    required this.viewport,
  });

  final double zoom;
  final Offset offset;

  /// Kích thước khung cắt (logical px) lúc người dùng bấm xác nhận.
  final Size viewport;
}

/// Hình dạng vùng sáng trên khung cắt.
enum CropMask {
  /// Avatar — hình tròn nội tiếp khung vuông.
  circle,

  /// Ảnh bìa — cả khung chữ nhật.
  rectangle,
}

/// Màn cắt ảnh: kéo để dịch, thanh trượt để phóng to; xác nhận trả về
/// [CropSelection]. Dùng chung cho avatar (khung tròn 1:1) và ảnh bìa (3:1).
class ImageCropView extends StatefulWidget {
  const ImageCropView({
    super.key,
    required this.title,
    required this.image,
    required this.busy,
    required this.onBack,
    required this.onClose,
    required this.onConfirm,
    required this.aspectRatio,
    required this.maxViewportWidth,
    required this.mask,
  });

  final String title;
  final ui.Image image;
  final bool busy;
  final VoidCallback onBack;
  final VoidCallback onClose;
  final Future<void> Function(CropSelection selection) onConfirm;

  /// Chiều rộng chia chiều cao của khung cắt.
  final double aspectRatio;

  /// Khung cắt co lại theo chỗ trống (hộp thoại hẹp trên điện thoại) nhưng
  /// không rộng hơn mức này.
  final double maxViewportWidth;
  final CropMask mask;

  @override
  State<ImageCropView> createState() => _ImageCropViewState();
}

class _ImageCropViewState extends State<ImageCropView> {
  static const double _minZoom = 1;
  static const double _maxZoom = 3;
  static const double _sidePadding = 16;

  double _zoom = _minZoom;
  Offset _offset = Offset.zero;
  Offset? _panStart;
  Offset _panStartOffset = Offset.zero;

  void _onPanStart(DragStartDetails details) {
    _panStart = details.localPosition;
    _panStartOffset = _offset;
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_panStart == null) return;
    setState(() {
      _offset = _panStartOffset + (details.localPosition - _panStart!);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AvatarFlowHeader(
          title: widget.title,
          onClose: widget.onClose,
          onBack: widget.onBack,
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = (constraints.maxWidth - _sidePadding * 2).clamp(
              0.0,
              widget.maxViewportWidth,
            );
            final viewport = Size(width, width / widget.aspectRatio);
            return Column(
              children: [
                Center(child: _buildViewport(viewport)),
                const SizedBox(height: 16),
                _buildZoomSlider(),
                const SizedBox(height: 8),
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: AppColors.divider,
                ),
                _buildActions(context, viewport),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildViewport(Size viewport) {
    return MouseRegion(
      // Vùng này kéo để chỉnh khung cắt chứ không phải bấm — bàn tay nắm nói
      // đúng việc đó hơn ngón trỏ.
      cursor: SystemMouseCursors.grab,
      child: GestureDetector(
        onPanStart: _onPanStart,
        onPanUpdate: _onPanUpdate,
        child: SizedBox.fromSize(
          size: viewport,
          child: ClipRect(
            child: CustomPaint(
              painter: _CropPainter(
                image: widget.image,
                zoom: _zoom,
                offset: _offset,
              ),
              foregroundPainter: _MaskPainter(widget.mask),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildZoomSlider() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          const Icon(Icons.remove, color: AppColors.textSecondary),
          Expanded(
            child: Slider(
              min: _minZoom,
              max: _maxZoom,
              value: _zoom,
              onChanged: (value) => setState(() => _zoom = value),
            ),
          ),
          const Icon(Icons.add, color: AppColors.textSecondary),
        ],
      ),
    );
  }

  Widget _buildActions(BuildContext context, Size viewport) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: widget.busy ? null : widget.onBack,
            style: TextButton.styleFrom(
              backgroundColor: AppColors.hover,
              foregroundColor: AppColors.textPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            child: Text(l10n.cancel),
          ),
          const SizedBox(width: 12),
          FilledButton(
            onPressed: widget.busy
                ? null
                : () => widget.onConfirm(
                    CropSelection(
                      zoom: _zoom,
                      offset: _offset,
                      viewport: viewport,
                    ),
                  ),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brandBlue,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            child: widget.busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(l10n.update),
          ),
        ],
      ),
    );
  }
}

/// Dựng lại đúng vùng người dùng thấy trong khung cắt ở kích thước [output],
/// xuất PNG (định dạng duy nhất `dart:ui` mã hoá được).
Future<Uint8List> renderCroppedImage(
  ui.Image src,
  CropSelection selection,
  Size output,
) async {
  final placement = _placeImage(src, selection.viewport, selection);
  // Nghịch đảo phép đặt ảnh: góc khung cắt (0,0)…(viewport) ứng với vùng nào
  // trên ảnh gốc.
  final srcRect = Rect.fromLTRB(
    -placement.left / placement.scale,
    -placement.top / placement.scale,
    (selection.viewport.width - placement.left) / placement.scale,
    (selection.viewport.height - placement.top) / placement.scale,
  );

  final recorder = ui.PictureRecorder();
  final outputRect = Offset.zero & output;
  ui.Canvas(recorder, outputRect).drawImageRect(
    src,
    srcRect,
    outputRect,
    Paint()..filterQuality = FilterQuality.high,
  );
  final rendered = await recorder.endRecording().toImage(
    output.width.round(),
    output.height.round(),
  );
  final byteData = await rendered.toByteData(format: ui.ImageByteFormat.png);
  return byteData!.buffer.asUint8List();
}

/// Vị trí + tỉ lệ vẽ ảnh trong khung: phủ kín khung (BoxFit.cover) × zoom,
/// căn giữa rồi dịch theo offset người dùng kéo.
({double left, double top, double scale}) _placeImage(
  ui.Image image,
  Size viewport,
  CropSelection selection,
) {
  final width = image.width.toDouble();
  final height = image.height.toDouble();
  final coverScale = viewport.width / width > viewport.height / height
      ? viewport.width / width
      : viewport.height / height;
  final scale = coverScale * selection.zoom;
  return (
    left: (viewport.width - width * scale) / 2 + selection.offset.dx,
    top: (viewport.height - height * scale) / 2 + selection.offset.dy,
    scale: scale,
  );
}

class _CropPainter extends CustomPainter {
  _CropPainter({required this.image, required this.zoom, required this.offset});

  final ui.Image image;
  final double zoom;
  final Offset offset;

  @override
  void paint(Canvas canvas, Size size) {
    final placement = _placeImage(
      image,
      size,
      CropSelection(zoom: zoom, offset: offset, viewport: size),
    );
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(
        placement.left,
        placement.top,
        image.width * placement.scale,
        image.height * placement.scale,
      ),
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      old.image != image || old.zoom != zoom || old.offset != offset;
}

/// Phủ mờ phần nằm ngoài vùng sẽ được giữ lại.
class _MaskPainter extends CustomPainter {
  _MaskPainter(this.mask);

  final CropMask mask;

  @override
  void paint(Canvas canvas, Size size) {
    if (mask == CropMask.rectangle) return;
    final outer = Path()..addRect(Offset.zero & size);
    final inner = Path()
      ..addOval(
        Rect.fromCircle(
          center: size.center(Offset.zero),
          radius: size.shortestSide / 2,
        ),
      );
    canvas.drawPath(
      Path.combine(PathOperation.difference, outer, inner),
      Paint()..color = Colors.white.withValues(alpha: 0.7),
    );
  }

  @override
  bool shouldRepaint(_MaskPainter old) => old.mask != mask;
}
