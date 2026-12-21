import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Một nút trong hàng action của composer (sticker, ảnh, đính kèm, Aa, mic…).
///
/// Stateless data — composer dựng list rồi truyền vào [ComposerActionRail].
/// Tách ra để khi thêm/bớt button không phải scroll giữa cây widget của
/// composer, đồng thời cho phép active state (vd Aa khi panel mở).
class ComposerAction {
  const ComposerAction({
    this.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final Key? key;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  /// Highlight nền + màu icon brand khi panel/sheet tương ứng đang mở.
  final bool active;
}

/// Hàng nút action ngang ở đầu composer. Render theo thứ tự list.
class ComposerActionRail extends StatelessWidget {
  const ComposerActionRail({super.key, required this.actions});

  final List<ComposerAction> actions;

  @override
  Widget build(BuildContext context) {
    // Nằm cùng dòng với ô nhập nên chỉ chiếm đúng bề ngang các nút.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final a in actions)
          IconButton(
            key: a.key,
            tooltip: a.tooltip,
            visualDensity: VisualDensity.compact,
            icon: Icon(
              a.icon,
              size: 24,
              color: a.active ? AppColors.brandBlue : AppColors.composerIcon,
            ),
            style: a.active
                ? IconButton.styleFrom(backgroundColor: AppColors.brandBlueSoft)
                : null,
            onPressed: a.onTap,
          ),
      ],
    );
  }
}
