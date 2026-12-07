import '../../../../core/theme/app_colors.dart';
import 'package:flutter/material.dart';

import '../../../../data/models/shared_item.dart';
import '../../widgets/video_poster.dart';
import 'media_thumb_image.dart';

// ─── Các Widget bổ trợ Mobile ───────────────────────────────────────────

class FilterChipMobile extends StatelessWidget {
  const FilterChipMobile({
    super.key,
    required this.label,
    required this.onTap,
    required this.icon,
    this.selected = false,
    this.showArrow = true,
  });

  final String label;
  final VoidCallback onTap;
  final IconData icon;
  final bool selected;
  final bool showArrow;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? const Color(0xFFE5F2FF) : const Color(0xFFF2F4F7);
    final border = selected ? AppColors.brandBlue : const Color(0xFFE4E6EB);
    final fg = selected ? AppColors.brandBlue : const Color(0xFF1C1F23);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  color: fg,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              if (showArrow) ...[
                const SizedBox(width: 2),
                Icon(Icons.keyboard_arrow_down, size: 15, color: fg),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class DayHeaderMobile extends StatelessWidget {
  const DayHeaderMobile({
    super.key,
    required this.label,
    this.isSelectMode = false,
    this.isSelectedAll = false,
    this.onSelectToggle,
  });

  final String label;
  final bool isSelectMode;
  final bool isSelectedAll;
  final VoidCallback? onSelectToggle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1C1F23),
            ),
          ),
          if (isSelectMode)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: onSelectToggle,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelectedAll
                        ? const Color(0xFF007AFF)
                        : Colors.black12,
                    border: Border.all(
                      color: isSelectedAll
                          ? const Color(0xFF007AFF)
                          : const Color(0xFFB0B0B0),
                      width: 1.5,
                    ),
                  ),
                  child: isSelectedAll
                      ? const Icon(Icons.check, color: Colors.white, size: 14)
                      : null,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class DaySeparatorMobile extends StatelessWidget {
  const DaySeparatorMobile({super.key});

  @override
  Widget build(BuildContext context) {
    return const SliverToBoxAdapter(
      child: Divider(height: 8, thickness: 8, color: Color(0xFFF4F5F7)),
    );
  }
}

class MediaThumbMobile extends StatelessWidget {
  const MediaThumbMobile({
    super.key,
    required this.item,
    this.onTap,
    this.isSelectMode = false,
    this.isSelected = false,
    this.onSelectToggle,
    this.onLongPress,
  });

  final MediaItem item;
  final VoidCallback? onTap;
  final bool isSelectMode;
  final bool isSelected;
  final VoidCallback? onSelectToggle;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        onLongPress: isSelectMode ? null : onLongPress,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(6),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (item.isVideo)
                VideoPoster(url: item.url)
              else
                MediaThumbImage(
                  item: item,
                  placeholder: const Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  errorWidget: const Center(
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: Colors.grey,
                    ),
                  ),
                ),
              if (item.isVideo)
                const Center(
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: Colors.black45,
                    child: Icon(
                      Icons.play_arrow,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ),
              if (isSelectMode)
                Positioned(
                  top: 6,
                  right: 6,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: onSelectToggle,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected
                              ? const Color(0xFF007AFF)
                              : Colors.black26,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: isSelected
                            ? const Icon(
                                Icons.check,
                                color: Colors.white,
                                size: 14,
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Trạng thái rỗng dùng chung cho mọi tab của kho lưu trữ.
///
/// Gom về một chỗ vì trước đây mỗi tab tự vẽ một kiểu — tab thì chỉ một dòng
/// chữ xám, tab thì có icon — nên chuyển tab trong cùng một kho lại thấy hai
/// phong cách khác nhau.
class StorageEmptySection extends StatelessWidget {
  const StorageEmptySection({
    super.key,
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: AppColors.brandBlue.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 44,
              color: AppColors.brandBlue.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class FooterCountMobile extends StatelessWidget {
  const FooterCountMobile({
    super.key,
    required this.itemsCount,
    required this.items,
  });

  final int itemsCount;
  final List<DateTime> items;

  @override
  Widget build(BuildContext context) {
    if (itemsCount == 0) return const SizedBox.shrink();
    final year = items.isNotEmpty ? items.first.year : DateTime.now().year;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Text(
          '$itemsCount items in $year',
          style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF757575),
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
