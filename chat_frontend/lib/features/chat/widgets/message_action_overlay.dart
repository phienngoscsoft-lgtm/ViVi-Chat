import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'bubble_anchor.dart';
import 'message_action_item.dart';
import 'reaction_picker.dart';

/// Lớp phủ tương tác tin nhắn cho **mobile**, dựng theo Zalo:
///
/// ```
///   ┌──────────────────────────┐  ← nền mờ + tối, tap để đóng
///   │        [ bubble ]        │  ← bubble gốc nổi lên, giữ nguyên chỗ cũ
///   │   ❤️ 👍 😆 😮 😢 😠      │  ← hàng reaction
///   │  ┌────────────────────┐  │
///   │  │ ↩  ➦  ☆  ⧉        │  │  ← thẻ hành động, lưới 4 cột
///   │  │ 📌 ☑  ⓘ  🗑        │  │
///   │  └────────────────────┘  │
///   └──────────────────────────┘
/// ```
///
/// Bubble được vẽ từ ảnh chụp trong [BubbleAnchor] nên mọi loại tin (text,
/// ảnh, file, poll…) đều hiện đúng như thật. Cụm bubble + reaction + thẻ
/// hành động được coi là **một khối**: nếu khối tràn đáy màn hình thì cả khối
/// trượt lên; bubble quá cao thì thu nhỏ theo tỉ lệ để vẫn đủ chỗ cho thẻ.
///
/// Trả về hành động người dùng chọn, hoặc null nếu đóng bằng tap nền / chọn
/// reaction.
///
/// Lớp phủ **nhận quyền sở hữu** `anchor.snapshot` và tự dispose khi bị gỡ
/// khỏi cây widget. Không dispose ảnh ở nơi gọi: future của route hoàn thành
/// ngay lúc pop, trong khi ảnh còn được vẽ suốt animation đóng.
Future<MessageMenuAction?> showMessageActionOverlay(
  BuildContext context, {
  required BubbleAnchor anchor,
  required bool isMe,
  required List<MessageActionItem> actions,
  required ValueChanged<String> onReact,
  String? selectedEmoji,
  bool showReactions = true,
}) {
  return Navigator.of(context, rootNavigator: true).push<MessageMenuAction>(
    PageRouteBuilder<MessageMenuAction>(
      opaque: false,
      barrierColor: Colors.transparent,
      barrierDismissible: false, // Nền tự xử lý tap để có hiệu ứng đóng mượt.
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (ctx, animation, _) => _MessageActionOverlay(
        animation: animation,
        anchor: anchor,
        isMe: isMe,
        actions: actions,
        selectedEmoji: selectedEmoji,
        showReactions: showReactions,
        onReact: (emoji) {
          Navigator.of(ctx).pop();
          onReact(emoji);
        },
      ),
    ),
  );
}

// Kích thước lấy theo Zalo mobile — thẻ hành động bám sát nội dung, không để
// khoảng trắng thừa quanh lưới.
const double _screenPadding = 12;
const double _blockGap = 8;
const double _cardRadius = 16;
const double _cardPadding = 4;
const int _actionColumns = 4;
const double _actionItemHeight = 64;
const double _reactionRowHeight = kWideReactionPickerHeight;

class _MessageActionOverlay extends StatefulWidget {
  const _MessageActionOverlay({
    required this.animation,
    required this.anchor,
    required this.isMe,
    required this.actions,
    required this.onReact,
    required this.showReactions,
    this.selectedEmoji,
  });

  final Animation<double> animation;
  final BubbleAnchor anchor;
  final bool isMe;
  final List<MessageActionItem> actions;
  final ValueChanged<String> onReact;
  final bool showReactions;
  final String? selectedEmoji;

  @override
  State<_MessageActionOverlay> createState() => _MessageActionOverlayState();
}

class _MessageActionOverlayState extends State<_MessageActionOverlay> {
  @override
  void dispose() {
    // Texture GPU của ảnh chụp bubble chỉ cần sống bằng đúng vòng đời lớp phủ.
    widget.anchor.snapshot?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final anchor = widget.anchor;
    final isMe = widget.isMe;
    final actions = widget.actions;
    final showReactions = widget.showReactions;

    final media = MediaQuery.of(context);
    final layout = _OverlayLayout.resolve(
      screen: media.size,
      viewPadding: media.padding,
      bubbleRect: anchor.rect,
      actionCount: actions.length,
      isMe: isMe,
      showReactions: showReactions,
    );

    final fade = CurvedAnimation(
      parent: widget.animation,
      curve: Curves.easeOut,
    );

    return Stack(
      children: [
        // Nền mờ — tap bất kỳ đâu ngoài cụm hành động thì đóng.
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
            left: layout.bubbleRect.left,
            top: layout.bubbleRect.top,
            width: layout.bubbleRect.width,
            height: layout.bubbleRect.height,
            child: FadeTransition(
              opacity: fade,
              child: RawImage(
                image: anchor.snapshot,
                width: layout.bubbleRect.width,
                height: layout.bubbleRect.height,
                fit: BoxFit.fill,
              ),
            ),
          ),
        if (showReactions)
          Positioned(
            left: _screenPadding,
            right: _screenPadding,
            top: layout.reactionTop,
            // Dải reaction trải hết bề ngang màn hình (kiểu Zalo) nên không
            // neo theo phía bubble nữa — emoji to, vùng chạm rộng, dễ bấm.
            child: _RiseIn(
              animation: fade,
              child: ReactionPicker(
                wide: true,
                selectedEmoji: widget.selectedEmoji,
                onSelect: widget.onReact,
              ),
            ),
          ),
        Positioned(
          left: _screenPadding,
          right: _screenPadding,
          top: layout.cardTop,
          child: _RiseIn(
            animation: fade,
            child: _ActionCard(
              actions: actions,
              onPick: (action) => Navigator.of(context).pop(action),
            ),
          ),
        ),
      ],
    );
  }
}

/// Kết quả tính vị trí của cụm bubble + reaction + thẻ hành động.
class _OverlayLayout {
  const _OverlayLayout({
    required this.bubbleRect,
    required this.reactionTop,
    required this.cardTop,
  });

  final Rect bubbleRect;
  final double reactionTop;
  final double cardTop;

  /// Đặt cụm sao cho: bubble giữ nguyên chỗ cũ khi còn đủ chỗ; nếu không thì
  /// trượt cả cụm lên; nếu bubble vẫn quá cao thì thu nhỏ theo tỉ lệ (neo mép
  /// phải cho tin của mình, mép trái cho tin của người khác).
  static _OverlayLayout resolve({
    required Size screen,
    required EdgeInsets viewPadding,
    required Rect bubbleRect,
    required int actionCount,
    required bool isMe,
    required bool showReactions,
  }) {
    final topLimit = viewPadding.top + _screenPadding;
    final bottomLimit = screen.height - viewPadding.bottom - _screenPadding;

    final rows = (actionCount / _actionColumns).ceil();
    final cardHeight = rows * _actionItemHeight + _cardPadding * 2;
    final reactionBlock = showReactions ? _reactionRowHeight + _blockGap : 0;
    final belowBubble = _blockGap + reactionBlock + cardHeight;

    final maxBubbleHeight = math.max(
      48.0,
      bottomLimit - topLimit - belowBubble,
    );
    final scale = math.min(1.0, maxBubbleHeight / bubbleRect.height);
    final width = bubbleRect.width * scale;
    final height = bubbleRect.height * scale;
    final left = isMe ? bubbleRect.right - width : bubbleRect.left;

    var top = bubbleRect.top;
    final overflow = top + height + belowBubble - bottomLimit;
    if (overflow > 0) top -= overflow;
    top = top.clamp(topLimit, math.max(topLimit, bottomLimit - height));

    final reactionTop = top + height + _blockGap;
    return _OverlayLayout(
      bubbleRect: Rect.fromLTWH(left, top, width, height),
      reactionTop: reactionTop,
      cardTop: showReactions
          ? reactionTop + _reactionRowHeight + _blockGap
          : reactionTop,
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
          begin: const Offset(0, 0.06),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({required this.actions, required this.onPick});

  final List<MessageActionItem> actions;
  final ValueChanged<MessageMenuAction> onPick;

  /// Chia danh sách hành động thành từng hàng 4 ô; hàng cuối có thể thiếu ô.
  List<List<MessageActionItem>> _rows() => [
    for (var start = 0; start < actions.length; start += _actionColumns)
      actions.sublist(start, math.min(start + _actionColumns, actions.length)),
  ];

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.paneBg,
      elevation: 8,
      borderRadius: BorderRadius.circular(_cardRadius),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(_cardPadding),
        // Lưới dựng tay thay cho GridView vì hai lý do:
        // 1. GridView vertical không có controller mặc định là `primary` →
        //    nó tự chèn padding bằng MediaQuery.padding (chiều cao status
        //    bar) vào đầu lưới, tạo mảng trắng lớn phía trên hàng đầu tiên.
        // 2. Chiều cao ô ở đây là hằng số, khớp chính xác với `cardHeight`
        //    mà _OverlayLayout dùng để định vị — childAspectRatio thì suy ra
        //    chiều cao từ bề rộng đo được nên hai bên dễ lệch nhau.
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final row in _rows())
              SizedBox(
                height: _actionItemHeight,
                child: Row(
                  children: [
                    for (var column = 0; column < _actionColumns; column++)
                      Expanded(
                        child: column < row.length
                            ? _ActionTile(
                                item: row[column],
                                onTap: () => onPick(row[column].action),
                              )
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.item, required this.onTap});

  final MessageActionItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconTheme.merge(
            data: IconThemeData(size: 22, color: item.color),
            child: item.icon,
          ),
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              item.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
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
