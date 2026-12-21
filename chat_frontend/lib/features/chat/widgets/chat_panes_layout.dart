import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/layout/responsive.dart';
import '../../../core/theme/app_colors.dart';
import 'side_panel_drawer.dart';

/// Sắp các khung của khu chat trên máy tính theo [paneLayout] (kiểu Zalo PC):
///
/// ```
/// singlePane            ┌────┬───────────────────────────┐  danh sách HOẶC nội dung
/// listAndChat           ┌────┬──────────┬────────────────┐  panel = ngăn kéo phủ nội dung
/// listChatAndSidePanel  ┌────┬──────────┬──────────┬─────┐  panel = cột bên phải
/// ```
///
/// Mỗi khung mang key cố định và giữ nguyên loại widget cha giữa các chế độ,
/// để kéo cửa sổ qua ngưỡng không dựng lại khung chat (mất tin đang soạn,
/// vị trí cuộn, kết nối realtime).
class ChatPanesLayout extends StatelessWidget {
  const ChatPanesLayout({
    super.key,
    required this.paneLayout,
    required this.navRail,
    required this.sidebar,
    required this.content,
    this.sidePanel,
    this.showSidebarInSinglePane = false,
    this.onDismissSidePanel,
  });

  /// Cột danh sách rộng như cột trái của Viber desktop.
  static const double sidebarWidth = 300;

  /// Bảng Info bên phải rộng như Viber desktop (~300px).
  static const double sidePanelWidth = 300;

  final PaneLayout paneLayout;
  final Widget navRail;

  /// Danh sách hội thoại / lưu trữ. `null` khi tab chiếm trọn phần còn lại
  /// (vd quản trị).
  final Widget? sidebar;

  /// Khung chat hoặc màn chào.
  final Widget content;

  /// Nội dung panel thông tin / tìm kiếm đang mở; `null` khi đóng.
  final Widget? sidePanel;

  /// Ở [PaneLayout.singlePane]: hiện danh sách thay cho [content].
  final bool showSidebarInSinglePane;

  final VoidCallback? onDismissSidePanel;

  bool get _singlePane => paneLayout == PaneLayout.singlePane;
  bool get _panelBesideContent => paneLayout == PaneLayout.listChatAndSidePanel;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Kiểu Viber: không có thanh dọc bên trái. Phần điều hướng
        // ([navRail]) là đầu cột danh sách; mục không có cột danh sách (quản
        // trị) vẫn giữ cột này để còn đường quay lại.
        final remainingWidth = constraints.maxWidth;
        final sidebarOnly =
            _singlePane && showSidebarInSinglePane && sidebar != null;
        final showSidebar = !_singlePane || sidebarOnly;
        final layout = Row(
          children: [
            if (showSidebar)
              SizedBox(
                key: const ValueKey('sidebar'),
                width: sidebarOnly
                    ? remainingWidth
                    : sidebarWidth.clamp(0.0, remainingWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    KeyedSubtree(
                      key: const ValueKey('nav-rail'),
                      child: navRail,
                    ),
                    Expanded(
                      child:
                          sidebar ?? const ColoredBox(color: AppColors.paneBg),
                    ),
                  ],
                ),
              ),
            if (showSidebar && !sidebarOnly) _divider('sidebar-divider'),
            if (!sidebarOnly)
              Expanded(key: const ValueKey('content'), child: _contentArea()),
            if (!sidebarOnly && _panelBesideContent && sidePanel != null) ...[
              _divider('side-panel-divider'),
              SizedBox(
                key: const ValueKey('side-panel'),
                width: sidePanelWidth,
                child: sidePanel,
              ),
            ],
          ],
        );
        return _withEscapeToDismiss(layout);
      },
    );
  }

  /// Khung nội dung luôn là con đầu tiên (có key) của cùng một `Stack`, dù
  /// ngăn kéo có mở hay không.
  Widget _contentArea() {
    final drawer = !_panelBesideContent && sidePanel != null;
    return Stack(
      children: [
        Positioned.fill(
          child: KeyedSubtree(
            key: const ValueKey('content-pane'),
            child: content,
          ),
        ),
        if (drawer)
          Positioned.fill(
            child: SidePanelDrawer(
              panelWidth: sidePanelWidth,
              onDismiss: onDismissSidePanel ?? () {},
              child: sidePanel!,
            ),
          ),
      ],
    );
  }

  /// Esc khi focus nằm trong ngăn kéo / danh sách. Khi focus trong khung
  /// chat, `ChatScreen` tự bắt Esc trước (xem binding ở đó).
  ///
  /// Luôn bọc (bindings rỗng khi không cần) — bọc có điều kiện sẽ đổi độ sâu
  /// cây và dựng lại toàn bộ khung mỗi lần mở/đóng ngăn kéo.
  Widget _withEscapeToDismiss(Widget layout) {
    final dismiss = onDismissSidePanel;
    final drawerOpen = !_panelBesideContent && sidePanel != null;
    return CallbackShortcuts(
      bindings: {
        if (drawerOpen && dismiss != null)
          const SingleActivator(LogicalKeyboardKey.escape): dismiss,
      },
      child: layout,
    );
  }

  static const double _dividerWidth = 1;

  static Widget _divider(String key) => VerticalDivider(
    key: ValueKey(key),
    width: _dividerWidth,
    color: AppColors.divider,
  );
}
