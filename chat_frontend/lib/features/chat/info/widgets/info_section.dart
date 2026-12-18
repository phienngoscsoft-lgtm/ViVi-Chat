import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_icons.dart';

/// Nhóm dòng thu gọn được trong bảng Info — Feature 013.
/// Header gồm title + chevron ([icon] giữ cho tương thích, không vẽ — Viber
/// không đặt biểu tượng trước tiêu đề nhóm). Tap header → toggle expand.
/// Khi expanded=false, child bị ẩn (vẫn giữ trong tree nhưng không render).
class InfoSection extends StatelessWidget {
  const InfoSection({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    required this.expanded,
    required this.onToggle,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final bool expanded;
  final VoidCallback onToggle;

  /// Action trailing nhỏ ở header (vd nút "Xem tất cả"). Hiển thị bên trái
  /// chevron khi non-null.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    // Kiểu Viber: không thẻ bo góc — mỗi nhóm là một dải trắng phẳng, ngăn
    // nhau bằng dải xám nhạt 8px; tiêu đề nhóm là một dòng cao ~44px.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ColoredBox(
          color: AppColors.infoSectionGap,
          child: SizedBox(height: 8),
        ),
        ColoredBox(
          color: AppColors.paneBg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                mouseCursor: WidgetStateMouseCursor.clickable,
                onTap: onToggle,
                child: Container(
                  constraints: const BoxConstraints(minHeight: _rowHeight),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      ?trailing,
                      Icon(
                        expanded ? AppIcons.collapse : AppIcons.expand,
                        size: 16,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
              if (expanded)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: child,
                ),
            ],
          ),
        ),
      ],
    );
  }

  static const double _rowHeight = 44;
}
