import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';

/// Thanh nút dọc hẹp hiện ở mép trái một dòng chat khi rê chuột đủ lâu (kiểu
/// Viber desktop): Đánh dấu đọc/chưa đọc · Xoá · Tắt/bật tiếng — ba việc hay
/// làm nhất mà không phải mở menu chuột phải.
class ConversationHoverActions extends StatelessWidget {
  const ConversationHoverActions({
    super.key,
    required this.hasUnread,
    required this.isMuted,
    required this.onToggleRead,
    required this.onDelete,
    required this.onToggleMute,
    required this.readTooltip,
    required this.deleteTooltip,
    required this.muteTooltip,
  });

  static const double width = 32;
  static const double _iconSize = 16;

  final bool hasUnread;
  final bool isMuted;
  final VoidCallback onToggleRead;
  final VoidCallback onDelete;
  final VoidCallback onToggleMute;
  final String readTooltip;
  final String deleteTooltip;
  final String muteTooltip;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: AppColors.paneBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 6,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _HoverActionButton(
            icon: hasUnread ? AppIcons.markRead : AppIcons.markUnread,
            tooltip: readTooltip,
            onTap: onToggleRead,
          ),
          _HoverActionButton(
            icon: AppIcons.delete,
            tooltip: deleteTooltip,
            onTap: onDelete,
          ),
          _HoverActionButton(
            icon: isMuted ? AppIcons.unmuted : AppIcons.muted,
            tooltip: muteTooltip,
            onTap: onToggleMute,
          ),
        ],
      ),
    );
  }
}

class _HoverActionButton extends StatelessWidget {
  const _HoverActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 24,
          height: 22,
          child: Icon(
            icon,
            size: ConversationHoverActions._iconSize,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
