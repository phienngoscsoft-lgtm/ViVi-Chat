import 'package:flutter/material.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/shared_item.dart';
import 'empty_state.dart';

/// Preview 5 link gần nhất — Feature 013 US4.
/// Hiển thị domain (đậm) + URL rút gọn (max ~40 ký tự) + ngày dd/MM.
class LinkListPreview extends StatelessWidget {
  const LinkListPreview({
    super.key,
    required this.items,
    this.onTap,
    this.maxItems = 5,
    this.isSelectMode = false,
    this.selectedItemIds = const {},
    this.onSelectToggle,
    this.onLongPress,
  });

  final List<LinkItem> items;
  final void Function(LinkItem)? onTap;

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
        message: AppLocalizations.of(context)!.noLinksShared,
      );
    }
    final shown = maxItems == null
        ? items
        : items.take(maxItems!).toList(growable: false);
    return Column(
      children: shown
          .map(
            (it) => _LinkTile(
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

class _LinkTile extends StatelessWidget {
  const _LinkTile({
    required this.item,
    this.onTap,
    this.isSelectMode = false,
    this.isSelected = false,
    this.onSelectToggle,
    this.onLongPress,
  });

  final LinkItem item;
  final VoidCallback? onTap;
  final bool isSelectMode;
  final bool isSelected;
  final VoidCallback? onSelectToggle;
  final VoidCallback? onLongPress;

  static const int _maxUrlChars = 40;

  @override
  Widget build(BuildContext context) {
    final shortUrl = item.url.length <= _maxUrlChars
        ? item.url
        : '${item.url.substring(0, _maxUrlChars)}…';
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
            child: const Icon(Icons.link, color: AppColors.brandBlue, size: 22),
          ),
        ],
      ),
      title: Text(
        item.domain,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        shortUrl,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
      ),
      trailing: isSelectMode
          ? null
          : Text(
              _ddmm(item.createdAt),
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
    );
  }

  static String _ddmm(DateTime ts) {
    final dd = ts.day.toString().padLeft(2, '0');
    final mm = ts.month.toString().padLeft(2, '0');
    return '$dd/$mm';
  }
}
