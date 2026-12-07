import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Panel thông tin / tìm kiếm hội thoại dạng ngăn kéo phủ từ bên phải, dùng
/// khi cửa sổ máy tính không đủ chỗ đặt panel cạnh khung chat (kiểu Zalo PC).
///
/// Đặt trong `Stack` của khung chat: lớp làm tối chỉ phủ đúng vùng đó nên cột
/// điều hướng và danh sách hội thoại vẫn bấm được.
class SidePanelDrawer extends StatelessWidget {
  const SidePanelDrawer({
    super.key,
    required this.panelWidth,
    required this.onDismiss,
    required this.child,
  });

  /// Chiều rộng mong muốn; bị kẹp ở [maxWidthFraction] vùng chứa khi vùng hẹp.
  final double panelWidth;

  final VoidCallback onDismiss;
  final Widget child;

  /// Chừa một dải khung chat bên trái để người dùng thấy mình vẫn ở hội thoại
  /// và có chỗ bấm ra ngoài đóng ngăn kéo.
  static const double maxWidthFraction = 0.9;

  static const Color _scrimColor = Color(0x4D000000);
  static const Duration _slideDuration = Duration(milliseconds: 200);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = panelWidth.clamp(
          0.0,
          constraints.maxWidth * maxWidthFraction,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                key: const ValueKey('side-panel-drawer-scrim'),
                behavior: HitTestBehavior.opaque,
                onTap: onDismiss,
                child: const ColoredBox(color: _scrimColor),
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              bottom: 0,
              width: width,
              child: TweenAnimationBuilder<Offset>(
                tween: Tween(begin: const Offset(1, 0), end: Offset.zero),
                duration: _slideDuration,
                curve: Curves.easeOutCubic,
                builder: (context, offset, panel) =>
                    FractionalTranslation(translation: offset, child: panel),
                child: Material(
                  color: AppColors.paneBg,
                  elevation: 8,
                  child: child,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
