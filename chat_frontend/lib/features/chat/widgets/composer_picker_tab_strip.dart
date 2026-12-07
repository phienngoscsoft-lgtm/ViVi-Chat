import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Một ô nguồn trên [ComposerPickerTabStrip]: nhãn chữ (GIF), biểu tượng dựng
/// sẵn (emoji, gần đây) hoặc ảnh bìa của một bộ sticker.
class ComposerPickerTabItem {
  const ComposerPickerTabItem.label({
    required this.id,
    required String this.label,
  }) : icon = null,
       coverUrl = null;

  const ComposerPickerTabItem.icon({
    required this.id,
    required IconData this.icon,
    required String this.label,
  }) : coverUrl = null;

  const ComposerPickerTabItem.cover({
    required this.id,
    required String this.coverUrl,
    required String this.label,
  }) : icon = null;

  final String id;

  /// Nhãn chữ khi ô không có [icon] / [coverUrl]; với hai loại kia thì đây là
  /// tên đọc được của ô, dùng cho semantics và ký tự thay thế lúc ảnh lỗi.
  final String? label;
  final IconData? icon;
  final String? coverUrl;
}

/// Thanh chọn nguồn của bảng emoji/sticker mobile, kiểu Zalo: GIF, emoji,
/// sticker gần đây và các bộ sticker nằm chung một hàng cuộn ngang ở trên
/// cùng, nút kho sticker ghim cố định bên phải.
class ComposerPickerTabStrip extends StatelessWidget {
  const ComposerPickerTabStrip({
    super.key,
    required this.items,
    required this.activeId,
    required this.onSelect,
    required this.onOpenStore,
  });

  final List<ComposerPickerTabItem> items;
  final String activeId;
  final ValueChanged<String> onSelect;
  final VoidCallback onOpenStore;

  static const double height = 52;
  static const double _cellSize = 38;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      color: AppColors.paneBg,
      child: Row(
        children: [
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 4),
              itemBuilder: (context, index) => Center(
                child: _TabCell(
                  item: items[index],
                  isActive: items[index].id == activeId,
                  onTap: () => onSelect(items[index].id),
                ),
              ),
            ),
          ),
          const VerticalDivider(
            width: 1,
            indent: 10,
            endIndent: 10,
            color: AppColors.divider,
          ),
          IconButton(
            icon: const Icon(
              Icons.storefront_outlined,
              size: 20,
              color: AppColors.textSecondary,
            ),
            onPressed: onOpenStore,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 44),
          ),
        ],
      ),
    );
  }
}

class _TabCell extends StatelessWidget {
  const _TabCell({
    required this.item,
    required this.isActive,
    required this.onTap,
  });

  final ComposerPickerTabItem item;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isActive,
      label: item.label,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: ComposerPickerTabStrip._cellSize,
          height: ComposerPickerTabStrip._cellSize,
          decoration: BoxDecoration(
            color: isActive ? AppColors.selected : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.all(4),
          child: _buildContent(),
        ),
      ),
    );
  }

  Widget _buildContent() {
    final tint = isActive ? AppColors.brandBlue : AppColors.textSecondary;
    if (item.coverUrl case final coverUrl?) {
      return CachedNetworkImage(
        imageUrl: coverUrl,
        fit: BoxFit.contain,
        memCacheWidth: 80,
        memCacheHeight: 80,
        errorWidget: (_, _, _) => _buildLabel(tint),
      );
    }
    if (item.icon case final icon?) {
      return Icon(icon, size: 22, color: tint);
    }
    return _buildBoxedLabel(tint);
  }

  /// Nhãn chữ đứng một mình (GIF) có viền bao để cân thị giác với các ô ảnh.
  Widget _buildBoxedLabel(Color tint) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: tint, width: 1.4),
        borderRadius: BorderRadius.circular(4),
      ),
      alignment: Alignment.center,
      child: FittedBox(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            item.label ?? '',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: tint,
            ),
          ),
        ),
      ),
    );
  }

  /// Ký tự thay thế khi ảnh bìa bộ sticker tải lỗi.
  Widget _buildLabel(Color tint) {
    final label = item.label ?? '';
    return Center(
      child: Text(
        label.isNotEmpty ? label[0].toUpperCase() : '?',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: tint,
        ),
      ),
    );
  }
}
