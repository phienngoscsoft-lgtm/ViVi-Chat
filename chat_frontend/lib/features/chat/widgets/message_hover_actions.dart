import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/safe_hover_region.dart';
import 'share_arrow_icon.dart';
import 'thumbs_up_outline_icon.dart';
import '../../../l10n/app_localizations.dart';

/// Hàng 3 nút action (quote / forward / more) trong hover toolbar — bố trí
/// **bên phải bubble** (peer) hoặc **bên trái bubble** (me), cách bubble một
/// khe gap. Presentational only — show/hide & positioning do [MessageBubble]
/// quản lý qua OverlayEntry.
class HoverActionRow extends StatelessWidget {
  const HoverActionRow({
    super.key,
    required this.onReply,
    required this.onForward,
    required this.onMore,
  });

  final VoidCallback onReply;

  /// Null với tin không chuyển tiếp được (nhắc hẹn) → ẩn hẳn nút chia sẻ, thay
  /// vì để một nút bấm vào không có gì xảy ra.
  final VoidCallback? onForward;
  final VoidCallback onMore;

  /// Chiều cao hàng (= chiều cao 1 nút). Public để parent dùng tính `top`
  /// trong Positioned khi canh giữa theo bubble.
  static const double height = 22;

  /// Icon chiếm 60% đường kính nút — phần còn lại là lề trong của vòng tròn.
  static const double _iconSize = height * 0.6;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _CircleButton(
            buildIcon: (color) =>
                Icon(Icons.format_quote, size: _iconSize, color: color),
            tooltip: AppLocalizations.of(context)!.reply,
            onTap: onReply,
            size: height,
          ),
          if (onForward != null) ...[
            const SizedBox(width: 4),
            _CircleButton(
              buildIcon: (color) =>
                  ShareArrowIcon(size: _iconSize, color: color),
              tooltip: AppLocalizations.of(context)!.share,
              onTap: onForward!,
              size: height,
            ),
          ],
          const SizedBox(width: 4),
          _CircleButton(
            buildIcon: (color) =>
                Icon(Icons.more_horiz, size: _iconSize, color: color),
            tooltip: AppLocalizations.of(context)!.moreOptions,
            onTap: onMore,
            size: height,
          ),
        ],
      ),
    );
  }
}

/// Nút like nhỏ "dán" vào góc dưới-phải bubble (peer) hoặc góc dưới-trái
/// bubble (me) — overlap nửa trong / nửa ngoài bubble theo style Messenger.
class HoverLikeButton extends StatelessWidget {
  const HoverLikeButton({super.key, required this.onTap});

  final VoidCallback onTap;

  /// Public để parent tính offset overlap so với bubble. Nhỉnh hơn nút action
  /// một chút: nút này là đường duy nhất mở bảng 6 emoji trên desktop nên phải
  /// dễ rê chuột trúng, dù nó nằm đè lên bubble.
  static const double size = 24;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: _CircleButton(
        // Giữ hình 👍 của emoji nhưng ở dạng nét viền đơn sắc — icon `thumb_up`
        // của Material là biểu tượng khác hẳn, nhìn thô so với emoji.
        buildIcon: (color) =>
            ThumbsUpOutlineIcon(size: size * 0.6, color: color),
        tooltip: AppLocalizations.of(context)!.addReaction,
        onTap: onTap,
        size: size,
      ),
    );
  }
}

class _CircleButton extends StatefulWidget {
  const _CircleButton({
    required this.buildIcon,
    required this.tooltip,
    required this.onTap,
    required this.size,
  });

  /// Dựng phần ruột của nút theo màu ứng với trạng thái hover hiện tại.
  final Widget Function(Color color) buildIcon;

  final String tooltip;
  final VoidCallback onTap;
  final double size;

  @override
  State<_CircleButton> createState() => _CircleButtonState();
}

class _CircleButtonState extends State<_CircleButton> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final iconColor = _hovering ? AppColors.brandBlue : AppColors.textSecondary;
    final bgColor = _hovering ? AppColors.brandBlueSoft : AppColors.paneBg;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: SafeHoverRegion(
        cursor: SystemMouseCursors.click,
        onHoverChanged: (hovered) => setState(() => _hovering = hovered),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: widget.size,
            height: widget.size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bgColor,
              shape: BoxShape.circle,
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1A000000),
                  blurRadius: 3,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: widget.buildIcon(iconColor),
          ),
        ),
      ),
    );
  }
}
