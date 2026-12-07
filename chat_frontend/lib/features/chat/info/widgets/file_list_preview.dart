import 'package:flutter/material.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/shared_item.dart';
import 'empty_state.dart';

/// Preview 5 file gần nhất — Feature 013 US3.
/// Icon theo mime, tên file, size human-readable, ngày dd/MM.
class FileListPreview extends StatelessWidget {
  const FileListPreview({
    super.key,
    required this.items,
    this.onTap,
    this.maxItems = 5,
    this.isSelectMode = false,
    this.selectedItemIds = const {},
    this.onSelectToggle,
    this.onLongPress,
  });

  final List<FileItem> items;
  final void Function(FileItem)? onTap;

  /// Số tile tối đa hiển thị. `null` = không cap (dùng cho màn "Kho lưu trữ"
  /// hiển thị toàn bộ list). Default 5 cho panel info preview.
  final int? maxItems;

  final bool isSelectMode;
  final Set<String> selectedItemIds;
  final void Function(String messageId)? onSelectToggle;
  final void Function(String messageId)? onLongPress;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return InfoSectionEmpty(
        message: AppLocalizations.of(context)!.noFilesShared,
      );
    }
    final shown = maxItems == null
        ? items
        : items.take(maxItems!).toList(growable: false);
    return Column(
      children: shown
          .map(
            (it) => _FileTile(
              item: it,
              onTap: onTap == null ? null : () => onTap!(it),
              isSelectMode: isSelectMode,
              isSelected: selectedItemIds.contains(it.messageId),
              onSelectToggle: onSelectToggle == null
                  ? null
                  : () => onSelectToggle!(it.messageId),
              onLongPress: onLongPress == null
                  ? null
                  : () => onLongPress!(it.messageId),
            ),
          )
          .toList(growable: false),
    );
  }
}

class _FileTile extends StatelessWidget {
  const _FileTile({
    required this.item,
    this.onTap,
    this.isSelectMode = false,
    this.isSelected = false,
    this.onSelectToggle,
    this.onLongPress,
  });

  final FileItem item;
  final VoidCallback? onTap;
  final bool isSelectMode;
  final bool isSelected;
  final VoidCallback? onSelectToggle;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(vertical: -2),
      onTap: isSelectMode ? onSelectToggle : onTap,
      onLongPress: isSelectMode ? null : onLongPress,
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isSelectMode) ...[
            GestureDetector(
              onTap: onSelectToggle,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected
                      ? const Color(0xFF007AFF)
                      : Colors.transparent,
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF007AFF)
                        : const Color(0xFFB0B0B0),
                    width: 1.5,
                  ),
                ),
                child: isSelected
                    ? const Icon(Icons.check, color: Colors.white, size: 14)
                    : null,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.paneAltBg,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Icon(
              _iconForMime(item.mime),
              color: AppColors.brandBlue,
              size: 22,
            ),
          ),
        ],
      ),
      title: Text(
        item.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
      subtitle: Text(
        _subtitle(item),
        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
      ),
    );
  }

  static String _subtitle(FileItem f) {
    final size = _humanSize(f.sizeBytes);
    final date = _ddmm(f.createdAt);
    return size == null ? date : '$size · $date';
  }

  static String? _humanSize(int? bytes) {
    if (bytes == null || bytes <= 0) return null;
    const units = ['B', 'KB', 'MB', 'GB'];
    double v = bytes.toDouble();
    int i = 0;
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return '${v.toStringAsFixed(v < 10 && i > 0 ? 1 : 0)} ${units[i]}';
  }

  static String _ddmm(DateTime ts) {
    final dd = ts.day.toString().padLeft(2, '0');
    final mm = ts.month.toString().padLeft(2, '0');
    return '$dd/$mm';
  }

  static IconData _iconForMime(String? mime) {
    if (mime == null) return Icons.insert_drive_file_outlined;
    final m = mime.toLowerCase();
    if (m.contains('pdf')) return Icons.picture_as_pdf_outlined;
    if (m.contains('zip') || m.contains('rar') || m.contains('compressed')) {
      return Icons.folder_zip_outlined;
    }
    if (m.contains('word') || m.contains('document')) {
      return Icons.description_outlined;
    }
    if (m.contains('sheet') || m.contains('excel')) {
      return Icons.table_chart_outlined;
    }
    if (m.contains('presentation') || m.contains('powerpoint')) {
      return Icons.slideshow_outlined;
    }
    return Icons.insert_drive_file_outlined;
  }
}
