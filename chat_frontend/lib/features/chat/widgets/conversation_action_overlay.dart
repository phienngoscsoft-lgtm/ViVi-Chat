import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'bubble_anchor.dart';

/// Hành động chọn được từ menu nhấn giữ một dòng hội thoại.
enum ConversationMenuAction {
  markUnread,
  markRead,
  togglePin,
  mute,
  unmute,
  moveToOther,
  hide,
  delete,
}

/// Một mục trong menu nhấn giữ.
class ConversationMenuItem {
  const ConversationMenuItem({
    required this.action,
    required this.icon,
    required this.label,
    this.isDestructive = false,
    this.dividerAbove = false,
  });

  final ConversationMenuAction action;
  final IconData icon;
  final String label;

  /// Vẽ chữ + icon màu đỏ (Xóa). Chỉ đổi màu, không đổi hành vi.
  final bool isDestructive;

  /// Kẻ vạch phân nhóm phía trên mục này.
  final bool dividerAbove;
}

/// Lớp phủ nhấn giữ một dòng hội thoại cho **mobile**, dựng theo Zalo:
///
/// ```
///   ┌──────────────────────────┐  ← nền mờ + tối, tap để đóng
///   │  ┌────────────────────┐  │
///   │  │ 👤 Bố          Wed │  │  ← dòng gốc nổi lên, giữ nguyên chỗ cũ
///   │  └────────────────────┘  │
///   │  ┌──────────────┐        │
///   │  │ 💬 Chưa đọc  │        │  ← menu, căn trái dưới dòng
///   │  │ 📌 Bỏ ghim   │        │
///   │  │ 🗑 Xóa       │        │
///   │  └──────────────┘        │
///   └──────────────────────────┘
/// ```
///
/// Dòng hội thoại được vẽ lại từ ảnh chụp trong [BubbleAnchor] — một widget
/// instance không thể có hai parent nên không gắn lại subtree gốc vào overlay.
///
/// Lớp phủ **nhận quyền sở hữu** `anchor.snapshot` và tự dispose khi bị gỡ khỏi
/// cây. Không dispose ảnh ở nơi gọi: future của route hoàn thành ngay lúc pop,
/// trong khi ảnh còn được vẽ suốt animation đóng.
Future<ConversationMenuAction?> showConversationActionOverlay(
  BuildContext context, {
  required BubbleAnchor anchor,
  required List<ConversationMenuItem> items,
}) {
  return Navigator.of(
    context,
    rootNavigator: true,
  ).push<ConversationMenuAction>(
    PageRouteBuilder<ConversationMenuAction>(
      opaque: false,
      barrierColor: Colors.transparent,
      // Nền tự xử lý tap để có hiệu ứng đóng mượt.
      barrierDismissible: false,
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (ctx, animation, _) => _ConversationActionOverlay(
        animation: animation,
        anchor: anchor,
        items: items,
      ),
    ),
  );
}

const double _screenPadding = 12;
const double _blockGap = 8;
const double _cardRadius = 14;
const double _menuWidth = 260;
const double _menuItemHeight = 56;
const double _dividerHeight = 9;

class _ConversationActionOverlay extends StatefulWidget {
  const _ConversationActionOverlay({
    required this.animation,
    required this.anchor,
    required this.items,
  });

  final Animation<double> animation;
  final BubbleAnchor anchor;
  final List<ConversationMenuItem> items;

  @override
  State<_ConversationActionOverlay> createState() =>
      _ConversationActionOverlayState();
}

class _ConversationActionOverlayState
    extends State<_ConversationActionOverlay> {
  @override
  void dispose() {
    // Texture GPU của ảnh chụp chỉ cần sống bằng đúng vòng đời lớp phủ.
    widget.anchor.snapshot?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final anchor = widget.anchor;
    final media = MediaQuery.of(context);
    final layout = _OverlayLayout.resolve(
      screen: media.size,
      viewPadding: media.padding,
      rowRect: anchor.rect,
      items: widget.items,
    );

    final fade = CurvedAnimation(
      parent: widget.animation,
      curve: Curves.easeOut,
    );

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).pop(),
            child: FadeTransition(
              opacity: fade,
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: Container(color: Colors.black.withValues(alpha: 0.28)),
              ),
            ),
          ),
        ),
        if (anchor.snapshot != null)
          Positioned(
            left: layout.rowRect.left,
            top: layout.rowRect.top,
            width: layout.rowRect.width,
            height: layout.rowRect.height,
            child: FadeTransition(
              opacity: fade,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(_cardRadius),
                child: RawImage(
                  image: anchor.snapshot,
                  width: layout.rowRect.width,
                  height: layout.rowRect.height,
                  fit: BoxFit.fill,
                ),
              ),
            ),
          ),
        Positioned(
          left: layout.menuLeft,
          top: layout.menuTop,
          width: _menuWidth,
          child: _RiseIn(
            animation: fade,
            child: _ActionMenuCard(
              items: widget.items,
              onPick: (action) => Navigator.of(context).pop(action),
            ),
          ),
        ),
      ],
    );
  }
}

/// Vị trí của dòng nổi + thẻ menu.
class _OverlayLayout {
  const _OverlayLayout({
    required this.rowRect,
    required this.menuTop,
    required this.menuLeft,
  });

  final Rect rowRect;
  final double menuTop;
  final double menuLeft;

  /// Dòng giữ nguyên chỗ cũ khi còn đủ chỗ cho menu bên dưới; nếu không thì cả
  /// cụm trượt lên. Menu căn trái theo dòng nhưng không tràn mép phải.
  static _OverlayLayout resolve({
    required Size screen,
    required EdgeInsets viewPadding,
    required Rect rowRect,
    required List<ConversationMenuItem> items,
  }) {
    final topLimit = viewPadding.top + _screenPadding;
    final bottomLimit = screen.height - viewPadding.bottom - _screenPadding;

    final menuHeight = menuHeightOf(items);
    final belowRow = _blockGap + menuHeight;

    // Dòng cao hơn phần còn lại của màn hình thì thu nhỏ theo tỉ lệ, giữ mép
    // trái vì menu neo theo mép này.
    final maxRowHeight = math.max(48.0, bottomLimit - topLimit - belowRow);
    final scale = math.min(1.0, maxRowHeight / rowRect.height);
    final width = rowRect.width * scale;
    final height = rowRect.height * scale;

    var top = rowRect.top;
    final overflow = top + height + belowRow - bottomLimit;
    if (overflow > 0) top -= overflow;
    top = top.clamp(topLimit, math.max(topLimit, bottomLimit - height));

    final maxLeft = math.max(
      _screenPadding,
      screen.width - _menuWidth - _screenPadding,
    );
    final menuLeft = rowRect.left.clamp(_screenPadding, maxLeft);

    return _OverlayLayout(
      rowRect: Rect.fromLTWH(rowRect.left, top, width, height),
      menuTop: top + height + _blockGap,
      menuLeft: menuLeft,
    );
  }

  /// Chiều cao thẻ menu — tính trước để biết cụm có tràn đáy không.
  static double menuHeightOf(List<ConversationMenuItem> items) {
    final dividers = items.where((item) => item.dividerAbove).length;
    return items.length * _menuItemHeight + dividers * _dividerHeight;
  }
}

class _ActionMenuCard extends StatelessWidget {
  const _ActionMenuCard({required this.items, required this.onPick});

  final List<ConversationMenuItem> items;
  final ValueChanged<ConversationMenuAction> onPick;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 8,
      borderRadius: BorderRadius.circular(_cardRadius),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in items) ...[
            if (item.dividerAbove)
              const Divider(height: _dividerHeight, color: AppColors.divider),
            _MenuRow(item: item, onTap: () => onPick(item.action)),
          ],
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.item, required this.onTap});

  final ConversationMenuItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = item.isDestructive
        ? const Color(0xFFFF3B30)
        : AppColors.textPrimary;

    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: SizedBox(
        height: _menuItemHeight,
        child: Row(
          children: [
            const SizedBox(width: 18),
            Icon(item.icon, size: 22, color: color),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, color: color),
              ),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }
}

/// Trượt lên nhẹ + mờ dần khi xuất hiện — bắt chước chuyển động của Zalo.
class _RiseIn extends StatelessWidget {
  const _RiseIn({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    );
  }
}
