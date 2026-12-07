import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/avatar.dart';
import '../../widgets/avatar_with_presence.dart';
import '../../../../l10n/app_localizations.dart';

/// Một lựa chọn sender trong dropdown — caller hoặc peer.
class SenderOption {
  final String id;
  final String label; // "Bạn" hoặc displayName của peer
  final String avatarSeed;

  /// Ảnh đại diện — null thì chip hiện chữ cái đầu của [label].
  final Avatar? avatar;

  const SenderOption({
    required this.id,
    required this.label,
    required this.avatarSeed,
    this.avatar,
  });
}

/// Chip "Người gửi" + dropdown menu chọn user trong DM.
/// Single-select; selected = null = không filter (tất cả).
class SenderFilterChip extends StatefulWidget {
  const SenderFilterChip({
    super.key,
    required this.options,
    required this.selectedId,
    required this.onSelected,
  });

  final List<SenderOption> options;
  final String? selectedId;
  final ValueChanged<String?> onSelected;

  @override
  State<SenderFilterChip> createState() => _SenderFilterChipState();
}

class _SenderFilterChipState extends State<SenderFilterChip> {
  final _key = GlobalKey();

  Future<void> _openMenu() async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final box = _key.currentContext!.findRenderObject() as RenderBox;
    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        box.localToGlobal(box.size.bottomLeft(Offset.zero), ancestor: overlay),
        box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );
    final picked = await showMenu<String?>(
      context: context,
      position: position,
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 280),
      items: [
        if (widget.selectedId != null)
          PopupMenuItem<String?>(
            value: null,
            child: Row(
              children: [
                const Icon(
                  Icons.close,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 12),
                Text(AppLocalizations.of(context)!.clearFilter),
              ],
            ),
          ),
        for (final opt in widget.options)
          PopupMenuItem<String?>(
            value: opt.id,
            child: Row(
              children: [
                AvatarWithPresence(
                  displayName: opt.label,
                  seed: opt.avatarSeed,
                  avatar: opt.avatar,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    opt.label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
                if (widget.selectedId == opt.id)
                  const Icon(Icons.check, size: 18, color: AppColors.brandBlue),
              ],
            ),
          ),
      ],
    );
    if (!mounted) return;
    // showMenu trả null khi user dismiss; cũng null khi chọn "Bỏ lọc".
    // Phân biệt: nếu user tap dismiss (outside) — không gọi onSelected.
    // PopupMenuItem<String?> value=null là valid → vẫn gọi.
    // Cách đơn giản: gọi onSelected luôn nếu là khác giá trị hiện tại.
    if (picked != widget.selectedId) widget.onSelected(picked);
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selectedId != null
        ? widget.options.where((o) => o.id == widget.selectedId).firstOrNull
        : null;
    final active = selected != null;
    final label = selected?.label ?? AppLocalizations.of(context)!.sender;

    return Material(
      key: _key,
      color: active
          ? AppColors.brandBlue.withValues(alpha: 0.12)
          : AppColors.paneAltBg,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        borderRadius: BorderRadius.circular(20),
        onTap: _openMenu,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.person_outline,
                size: 16,
                color: active ? AppColors.brandBlue : AppColors.textPrimary,
              ),
              const SizedBox(width: 4),
              // Flexible: panel hẹp hoặc tên người gửi dài → ellipsis thay
              // vì tràn (cùng cách DateFilterChip).
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: active ? AppColors.brandBlue : AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.keyboard_arrow_down,
                size: 16,
                color: active ? AppColors.brandBlue : AppColors.textPrimary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
