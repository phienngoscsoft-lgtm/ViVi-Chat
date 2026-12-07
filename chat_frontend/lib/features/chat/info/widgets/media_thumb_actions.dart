import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/safe_hover_region.dart';
import '../../../../l10n/app_localizations.dart';
import '../../widgets/share_arrow_icon.dart';

/// 7 hành động khả dụng khi hover trên thumbnail Ảnh/Video.
/// `recall` chỉ available với tin do chính user gửi (`canRecall=true`).
/// `viewSource` điều hướng về tin nhắn gốc trong khung chat.
enum MediaThumbActionType {
  share, // icon chia sẻ trên overlay (cũng có trong popup menu)
  copy,
  download,
  viewSource,
  hideForMe,
  recall,
}

/// Wrap quanh 1 thumbnail Ảnh/Video. Khi user hover trên desktop:
/// - Hiện 2 icon ở góc trên-trái: "Chia sẻ" và "Tuỳ chọn" (⋯).
/// - Tap "Chia sẻ" → emit `MediaThumbActionType.share`.
/// - Tap "Tuỳ chọn" → mở popup menu, mỗi item emit action tương ứng.
///
/// Hover-only desktop pattern: mobile không có hover → caller có thể wrap
/// chính widget này với long-press handler riêng (Zalo mobile pattern), phase
/// này MVP chỉ làm desktop hover.
class MediaThumbWithActions extends StatefulWidget {
  const MediaThumbWithActions({
    super.key,
    required this.child,
    required this.canRecall,
    required this.onAction,
  });

  final Widget child;

  /// `true` nếu tin gốc do user hiện tại gửi → cho phép Thu hồi.
  /// `false` → ẩn item "Thu hồi" trong popup menu.
  final bool canRecall;

  final void Function(MediaThumbActionType) onAction;

  @override
  State<MediaThumbWithActions> createState() => _MediaThumbWithActionsState();
}

class _MediaThumbWithActionsState extends State<MediaThumbWithActions> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SafeHoverRegion(
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_hovered)
            Positioned(
              top: 6,
              left: 6,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _OverlayIconButton(
                    icon: const ShareArrowIcon(),
                    tooltip: l10n.share,
                    onTap: () => widget.onAction(MediaThumbActionType.share),
                  ),
                  const SizedBox(width: 4),
                  _OverlayMenuButton(
                    canRecall: widget.canRecall,
                    onAction: widget.onAction,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Icon button nền trắng bo tròn 4px, dùng cho overlay trên thumbnail.
class _OverlayIconButton extends StatelessWidget {
  const _OverlayIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  /// Widget icon (thường là [Icon]) — cỡ và màu do nút áp qua `IconTheme`.
  final Widget icon;

  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Widget child = IconTheme.merge(
      data: const IconThemeData(size: 16, color: AppColors.textPrimary),
      child: icon,
    );
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(4),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Nút "⋯" mở popup menu các action. Tách riêng vì cần `showMenu` neo theo
/// vị trí nút (RelativeRect tính từ RenderBox global position).
class _OverlayMenuButton extends StatelessWidget {
  const _OverlayMenuButton({required this.canRecall, required this.onAction});

  final bool canRecall;
  final void Function(MediaThumbActionType) onAction;

  // 280px đủ chứa label dài nhất "Xoá ở cả người nhận (Thu hồi)" trên 1 dòng
  // (icon 18 + gap 12 + text ~210 + padding 2×16 ≈ 272). 240 cũ làm wrap.
  static const _menuWidth = 280.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _OverlayIconButton(
      icon: const Icon(Icons.more_horiz),
      tooltip: l10n.options,
      onTap: () => _openMenu(context),
    );
  }

  Future<void> _openMenu(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final position = box.localToGlobal(Offset.zero, ancestor: overlay);
    final size = box.size;
    final l10n = AppLocalizations.of(context)!;
    final picked = await showMenu<MediaThumbActionType>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy + size.height + 4,
        overlay.size.width - position.dx - _menuWidth,
        0,
      ),
      // Đồng bộ với menu cột 3 (message_context_menu): nền trắng paneBg,
      // elevation 6 — bỏ tint mặc định của Material 3.
      color: AppColors.paneBg,
      elevation: 6,
      constraints: const BoxConstraints(
        minWidth: _menuWidth,
        maxWidth: _menuWidth,
      ),
      items: <PopupMenuEntry<MediaThumbActionType>>[
        _item(
          MediaThumbActionType.copy,
          const Icon(Icons.copy_outlined),
          l10n.copy,
        ),
        _item(MediaThumbActionType.share, const ShareArrowIcon(), l10n.share),
        _item(
          MediaThumbActionType.viewSource,
          const Icon(Icons.subdirectory_arrow_right),
          l10n.viewOriginalMessage,
        ),
        _item(
          MediaThumbActionType.download,
          const Icon(Icons.download_outlined),
          l10n.downloadToDevice,
        ),
        const PopupMenuDivider(),
        _item(
          MediaThumbActionType.hideForMe,
          const Icon(Icons.delete_outline),
          l10n.deleteForMeOnly,
          destructive: true,
        ),
        if (canRecall)
          _item(
            MediaThumbActionType.recall,
            const Icon(Icons.undo),
            l10n.recallForEveryone,
            destructive: true,
          ),
      ],
    );
    if (picked != null) onAction(picked);
  }

  /// Style đồng bộ với `message_context_menu.dart` (menu cột 3): icon 18px
  /// trái + gap 12px + text 14px; destructive dùng `Colors.red.shade600`;
  /// PopupMenuItem height=40.
  PopupMenuItem<MediaThumbActionType> _item(
    MediaThumbActionType value,
    Widget icon,
    String label, {
    bool destructive = false,
  }) {
    final color = destructive ? Colors.red.shade600 : AppColors.textPrimary;
    return PopupMenuItem<MediaThumbActionType>(
      value: value,
      height: 40,
      child: Row(
        children: [
          IconTheme.merge(
            data: IconThemeData(size: 18, color: color),
            child: icon,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label, style: TextStyle(fontSize: 14, color: color)),
          ),
        ],
      ),
    );
  }
}
