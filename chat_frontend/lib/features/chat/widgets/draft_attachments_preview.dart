import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../services/clipboard_service.dart';
import '../media_window/media_viewer_launcher.dart';
import '../media_window/media_viewer_open_request.dart';
import 'media_gallery_models.dart';

/// Khung ảnh/tệp chờ gửi phía trên ô soạn (kiểu Zalo PC): số mục đang chờ,
/// nút xoá tất cả, dải ảnh thu nhỏ và ô "+" để chọn thêm ảnh.
class DraftAttachmentsPreview extends StatelessWidget {
  const DraftAttachmentsPreview({
    super.key,
    required this.files,
    required this.onRemove,
    required this.onRemoveAll,
    this.onAddImages,
  });

  final List<ClipboardFile> files;

  /// Nhận index của mục bị xoá.
  final ValueChanged<int> onRemove;
  final VoidCallback onRemoveAll;

  /// `null` = ẩn ô "+" (đã đủ số mục cho phép, hoặc không chọn thêm được).
  final VoidCallback? onAddImages;

  static const double _tileSize = 72;
  static const double _tileGap = 10;

  /// Nút xoá nhô ra khỏi góc ảnh chừng này; dải ảnh chừa sẵn chỗ để nút không
  /// bị cắt và cả nút đều bấm được.
  static const double _removeButtonOverhang = 6;

  /// Mở ảnh thứ [index] bằng đúng trình xem của ảnh đã gửi, lướt được qua các
  /// ảnh khác đang chờ.
  void _openViewer(BuildContext context, int index) {
    // Trình xem xếp mới → cũ (mũi tên phải = ảnh mới hơn): đảo lại để mũi tên
    // phải sang đúng ảnh nằm bên phải trong khung.
    final imageIndexes = [
      for (int i = files.length - 1; i >= 0; i--)
        if (_isImage(files[i])) i,
    ];
    unawaited(
      openMediaViewer(
        context,
        MediaViewerOpenRequest(
          items: [
            for (final i in imageIndexes)
              MediaGalleryItem.unsent(
                id: 'draft-$i',
                bytes: files[i].bytes,
                mime: files[i].mimeType,
              ),
          ],
          initialIndex: imageIndexes.indexOf(index),
          headerTitle: AppLocalizations.of(
            context,
          )!.draftImageCount(imageIndexes.length),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final onAddImages = this.onAddImages;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: const BoxDecoration(
        color: AppColors.paneBg,
        border: Border(bottom: BorderSide(color: AppColors.divider, width: 1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DraftHeader(files: files, onRemoveAll: onRemoveAll),
          SizedBox(
            height: _tileSize + _removeButtonOverhang,
            child: ScrollConfiguration(
              // Desktop mặc định không kéo ngang được bằng chuột: nhiều ảnh là
              // ô "+" ở cuối nằm ngoài tầm với.
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (int index = 0; index < files.length; index++)
                    _DraftTile(
                      file: files[index],
                      onOpen: _isImage(files[index])
                          ? () => _openViewer(context, index)
                          : null,
                      onRemove: () => onRemove(index),
                    ),
                  if (onAddImages != null) _AddImagesTile(onTap: onAddImages),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "3 ảnh" bên trái, "Xoá tất cả" bên phải.
class _DraftHeader extends StatelessWidget {
  const _DraftHeader({required this.files, required this.onRemoveAll});

  final List<ClipboardFile> files;
  final VoidCallback onRemoveAll;

  /// Chữ xám, rê chuột vào thì đổi xanh; không có nền loang như nút mặc định.
  static final ButtonStyle _removeAllStyle = ButtonStyle(
    foregroundColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.hovered)
          ? AppColors.brandBlue
          : AppColors.textSecondary,
    ),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
    minimumSize: const WidgetStatePropertyAll(Size.zero),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasOnlyImages = files.every(_isImage);
    return Row(
      children: [
        Expanded(
          child: Text(
            hasOnlyImages
                ? l10n.draftImageCount(files.length)
                : l10n.draftFileCount(files.length),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        TextButton(
          onPressed: onRemoveAll,
          style: _removeAllStyle,
          // Cỡ chữ đặt ở đây chứ không ở [_removeAllStyle]: textStyle của nút
          // THAY kiểu chữ của theme nên sẽ làm mất font Inter.
          child: Text(
            l10n.draftRemoveAll,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400),
          ),
        ),
      ],
    );
  }
}

bool _isImage(ClipboardFile file) => file.mimeType.startsWith('image/');

class _DraftTile extends StatelessWidget {
  const _DraftTile({
    required this.file,
    required this.onOpen,
    required this.onRemove,
  });

  final ClipboardFile file;

  /// `null` với tệp không phải ảnh — chưa gửi nên chưa có gì để xem trước.
  final VoidCallback? onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        right:
            DraftAttachmentsPreview._tileGap -
            DraftAttachmentsPreview._removeButtonOverhang,
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.only(
              top: DraftAttachmentsPreview._removeButtonOverhang,
              right: DraftAttachmentsPreview._removeButtonOverhang,
            ),
            child: _wrapWithOpen(
              Container(
                width: DraftAttachmentsPreview._tileSize,
                height: DraftAttachmentsPreview._tileSize,
                decoration: BoxDecoration(
                  color: AppColors.paneAltBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.divider, width: 1),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: _isImage(file)
                      ? Image.memory(file.bytes, fit: BoxFit.cover)
                      : const Center(
                          child: Icon(
                            Icons.insert_drive_file,
                            color: AppColors.textSecondary,
                            size: 28,
                          ),
                        ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: onRemove,
                child: Container(
                  // Xám nhạt cho dịu mắt; viền trắng tách nút khỏi ảnh nền sáng
                  // lẫn nền tối.
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.paneBg),
                  ),
                  padding: const EdgeInsets.all(3),
                  child: const Icon(
                    Icons.close,
                    color: AppColors.composerIcon,
                    size: 12,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _wrapWithOpen(Widget thumbnail) {
    final onOpen = this.onOpen;
    if (onOpen == null) return thumbnail;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onOpen, child: thumbnail),
    );
  }
}

/// Ô viền nét đứt có dấu "+", đứng sau ảnh cuối cùng.
class _AddImagesTile extends StatelessWidget {
  const _AddImagesTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        top: DraftAttachmentsPreview._removeButtonOverhang,
      ),
      child: Tooltip(
        message: AppLocalizations.of(context)!.draftAddImages,
        child: CustomPaint(
          foregroundPainter: const _DashedBorderPainter(),
          child: Material(
            color: AppColors.paneAltBg,
            borderRadius: _DashedBorderPainter.borderRadius,
            child: InkWell(
              onTap: onTap,
              borderRadius: _DashedBorderPainter.borderRadius,
              child: const SizedBox.square(
                dimension: DraftAttachmentsPreview._tileSize,
                child: Icon(Icons.add, size: 24, color: AppColors.composerIcon),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter();

  static const BorderRadius borderRadius = BorderRadius.all(Radius.circular(8));
  static const double _dashLength = 5;
  static const double _dashGap = 4;
  static const double _strokeWidth = 1.2;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.textSecondary
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth;
    final outline = Path()
      ..addRRect(
        borderRadius.toRRect((Offset.zero & size).deflate(_strokeWidth / 2)),
      );
    for (final metric in outline.computeMetrics()) {
      for (
        double start = 0;
        start < metric.length;
        start += _dashLength + _dashGap
      ) {
        canvas.drawPath(metric.extractPath(start, start + _dashLength), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) => false;
}
