import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Đường kính đĩa tròn chứa icon.
const double _tileCircleSize = 48;

/// Khoảng cách từ đĩa tròn xuống nhãn.
const double _tileLabelGap = 8;

/// Một ô tiện ích trong lưới "Tuỳ chọn khác" của composer trên mobile.
///
/// Mỗi ô là một đĩa tròn màu + nhãn ngắn bên dưới. Icon có thể là [icon]
/// (thường gặp) hoặc [iconText] khi ký hiệu là chữ — "GIF", "Aa" — giống Zalo.
class ComposerMoreItem {
  const ComposerMoreItem({
    required this.label,
    required this.color,
    required this.onTap,
    this.icon,
    this.iconText,
  }) : assert(
         icon != null || iconText != null,
         'Ô tiện ích phải có icon hoặc iconText',
       );

  final String label;

  /// Màu nền đĩa tròn. Panel tự pha thêm một tông đậm hơn để tạo gradient chéo.
  final Color color;

  final VoidCallback onTap;
  final IconData? icon;
  final String? iconText;
}

/// Bảng tiện ích dạng lưới 4 cột bung ra dưới ô soạn tin khi bấm nút "…" trên
/// mobile — thay cho menu dọc của bản desktop. Panel chiếm đúng chỗ bàn phím
/// (parent bọc trong `SizedBox` có chiều cao cố định) nên bấm ra ngoài không
/// cần barrier: người dùng đóng bằng chính nút "…".
class ComposerMorePanel extends StatelessWidget {
  const ComposerMorePanel({super.key, required this.items});

  final List<ComposerMoreItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.paneBg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final minRowHeight = _minRowHeight(MediaQuery.textScalerOf(context));
          final fittedRowHeight = _fittedRowHeight(constraints.maxHeight);
          final fitsWithoutScroll = fittedRowHeight >= minRowHeight;
          // Ít ô (hội thoại tắt bớt tiện ích) thì đừng kéo dãn ô cho đầy khung
          // — giữ ô đúng tầm và chừa chỗ trống ở dưới.
          final rowHeight = fitsWithoutScroll
              ? fittedRowHeight.clamp(minRowHeight, _maxRowHeight)
              : minRowHeight;
          return GridView(
            padding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: _verticalPadding,
            ),
            // Lưới vừa khung thì không cuộn — để cú vuốt dọc thuộc về panel
            // (vuốt xuống đóng như bàn phím) thay vì bị GridView nuốt mất.
            physics: fitsWithoutScroll
                ? const NeverScrollableScrollPhysics()
                : null,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: _columnCount,
              mainAxisSpacing: _rowSpacing,
              mainAxisExtent: rowHeight,
            ),
            children: [for (final item in items) _MoreTile(item: item)],
          );
        },
      ),
    );
  }

  /// Chia đều chiều cao panel cho các hàng để mọi ô hiện trọn, không cần cuộn.
  double _fittedRowHeight(double panelHeight) {
    final rowCount = (items.length / _columnCount).ceil();
    if (rowCount == 0 || !panelHeight.isFinite) return 0;
    final usable =
        panelHeight - _verticalPadding * 2 - _rowSpacing * (rowCount - 1);
    return usable / rowCount;
  }
}

const int _columnCount = 4;
const double _rowSpacing = 10;
const double _verticalPadding = 12;

/// Chiều cao tối đa một hàng — ô to hơn nữa trông trống trải, lệch kiểu Zalo.
const double _maxRowHeight = 104;

/// Chiều cao tối thiểu một hàng: đĩa tròn + khoảng đệm + nhãn hai dòng ("Chia
/// sẻ danh thiếp"). Thấp hơn thì chữ bị cắt nên lưới chuyển sang cuộn — tính
/// theo cỡ chữ hệ thống để người chỉnh chữ to vẫn đọc đủ nhãn.
double _minRowHeight(TextScaler textScaler) {
  const labelFontSize = 12.5;
  const labelLineHeight = 1.2;
  const labelMaxLines = 2;
  final labelHeight =
      textScaler.scale(labelFontSize) * labelLineHeight * labelMaxLines;
  return _tileCircleSize + _tileLabelGap + labelHeight.ceilToDouble();
}

class _MoreTile extends StatelessWidget {
  const _MoreTile({required this.item});

  final ComposerMoreItem item;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: item.onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: _tileCircleSize,
            height: _tileCircleSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  item.color,
                  // Tông đậm hơn một nấc ở góc dưới — đĩa tròn của Zalo có
                  // chuyển sắc nhẹ chứ không phẳng.
                  Color.lerp(item.color, Colors.black, 0.18)!,
                ],
              ),
            ),
            child: Center(
              child: item.icon != null
                  ? Icon(item.icon, size: 22, color: AppColors.textInverse)
                  : Text(
                      item.iconText!,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textInverse,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: _tileLabelGap),
          Flexible(
            child: Text(
              item.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.2,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
