import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'message_context_menu.dart';

/// Khung menu ngữ cảnh cho các thẻ trong hội thoại (bình chọn, nhắc hẹn…).
///
/// Dùng **đúng cơ chế định vị của menu tin nhắn**: một góc menu nằm tại con
/// trỏ, hướng bung do chỗ trống quanh đó quyết định, và toạ độ quy về **root
/// overlay**.
///
/// Root overlay là điểm mấu chốt: app dùng `ShellRoute` của go_router nên có
/// Overlay lồng chỉ chiếm pane phải. Đo theo overlay local thì menu lệch đúng
/// bằng bề rộng NavRail + cột danh sách hội thoại — chính là lỗi lệch đã gặp.

/// Một mục trong menu. `T` là kiểu hành động mà menu trả về.
@immutable
class CardMenuEntry<T> {
  const CardMenuEntry({
    required this.action,
    required this.icon,
    required this.label,
    this.iconColor,
    this.enabled = true,
    this.destructive = false,
  });

  final T action;

  /// Widget icon (thường là [Icon]) — kích thước/màu do menu áp qua
  /// `IconTheme`, nên nơi gọi chỉ cần truyền `Icon(Icons.x)`.
  final Widget icon;

  final String label;
  final Color? iconColor;
  final bool enabled;

  /// Hành động không lùi được — tô đỏ như nhóm thu hồi/xoá của menu tin nhắn.
  final bool destructive;
}

/// Mở menu tại [globalPosition]; trả về hành động được chọn, null khi đóng.
Future<T?> showCardContextMenu<T>(
  BuildContext context, {
  required Offset globalPosition,
  required List<CardMenuEntry<T>> items,
}) async {
  final overlayState = Overlay.of(context, rootOverlay: true);
  final overlay = overlayState.context.findRenderObject() as RenderBox?;
  if (overlay == null) return null;

  final overlaySize = overlay.size;
  final anchorPoint = globalPosition - overlay.localToGlobal(Offset.zero);

  final layout = MessageMenuLayout.resolve(
    overlaySize: overlaySize,
    anchorPoint: anchorPoint,
    menuHeight:
        _menuVerticalPadding * 2 +
        _menuBorderWidth * 2 +
        items.length * _menuItemHeight,
    // Thẻ nằm giữa khung chat hoặc trong bảng bên phải, không thuộc về "mình"
    // hay "người khác" → không có hướng ưu tiên; để layout chọn phía rộng hơn.
    isMe: false,
  );

  if (!context.mounted) return null;

  return Navigator.of(context, rootNavigator: true).push<T>(
    PageRouteBuilder(
      opaque: false,
      barrierDismissible: true,
      barrierColor: Colors.transparent,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (ctx, _, _) => Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(ctx).pop(),
            child: const SizedBox.expand(),
          ),
          Positioned(
            left: layout.left,
            top: layout.top,
            bottom: layout.bottom,
            child: Container(
              width: MessageMenuLayout.menuWidth,
              constraints: BoxConstraints(maxHeight: layout.maxHeight),
              decoration: BoxDecoration(
                color: AppColors.paneBg,
                borderRadius: BorderRadius.circular(_menuCornerRadius),
                border: Border.all(
                  color: AppColors.divider,
                  width: _menuBorderWidth,
                ),
                boxShadow: const [_menuShadow],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(_menuCornerRadius),
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    vertical: _menuVerticalPadding,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final entry in items)
                        _CardMenuItem<T>(
                          entry: entry,
                          onTap: () => Navigator.of(ctx).pop(entry.action),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

// Kích thước dùng chung cho lúc dựng widget lẫn lúc tính hình học, để chiều
// cao đo được luôn khớp chiều cao vẽ ra.
const double _menuItemHeight = 44;
const double _menuVerticalPadding = 6;
const double _menuBorderWidth = 1;
const double _menuCornerRadius = 14;
const double _menuIconSize = 20;

const BoxShadow _menuShadow = BoxShadow(
  color: Color(0x1F0B1B34),
  blurRadius: 28,
  spreadRadius: -4,
  offset: Offset(0, 10),
);

class _CardMenuItem<T> extends StatelessWidget {
  const _CardMenuItem({required this.entry, required this.onTap});

  final CardMenuEntry<T> entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = !entry.enabled
        ? AppColors.textSecondary
        : (entry.destructive ? AppColors.danger : AppColors.textPrimary);
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: entry.enabled ? onTap : null,
      child: SizedBox(
        height: _menuItemHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              IconTheme.merge(
                data: IconThemeData(
                  size: _menuIconSize,
                  color: entry.enabled ? (entry.iconColor ?? color) : color,
                ),
                child: entry.icon,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  entry.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, color: color),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
