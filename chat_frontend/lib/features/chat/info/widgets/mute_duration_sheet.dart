import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';

/// Kết quả khi user chọn 1 option trong dialog mute.
class MuteSelection {
  /// null = unmute. -1 = vĩnh viễn. >0 = số phút mute.
  final int? durationMinutes;
  const MuteSelection(this.durationMinutes);

  // 4 preset cố định + 1 unmute. "Cho đến 8:00 AM" tính runtime trong
  // [_until8amMinutes] vì giá trị phụ thuộc giờ hiện tại.
  static const oneHour = MuteSelection(60);
  static const fourHours = MuteSelection(240);
  static const forever = MuteSelection(-1);
  static const unmute = MuteSelection(null);

  /// "Cho đến 8:00 AM" — tính số phút từ now đến 8:00 sáng tiếp theo.
  /// Nếu hiện tại < 8:00 sáng cùng ngày → 8:00 hôm nay; ngược lại → 8:00 hôm sau.
  static MuteSelection until8AM() {
    final now = DateTime.now();
    var target = DateTime(now.year, now.month, now.day, 8);
    if (!target.isAfter(now)) target = target.add(const Duration(days: 1));
    final mins = target.difference(now).inMinutes;
    return MuteSelection(mins);
  }
}

/// Dialog xác nhận tắt thông báo — style Zalo PC.
/// Title "Xác nhận" + radio group 4 lựa chọn + Hủy/Đồng ý.
/// Nếu [isMuted]=true, thêm option "Bỏ tắt thông báo" ở cuối list.
Future<MuteSelection?> showMuteDurationSheet(
  BuildContext context, {
  required bool isMuted,
}) {
  return showDialog<MuteSelection>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _MuteDialog(isMuted: isMuted),
  );
}

class _MuteDialog extends StatefulWidget {
  const _MuteDialog({required this.isMuted});

  final bool isMuted;

  @override
  State<_MuteDialog> createState() => _MuteDialogState();
}

class _MuteDialogState extends State<_MuteDialog> {
  // Mặc định chọn "Trong 1 giờ" (giống Zalo).
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final options = [
      _MuteOption(l10n.mute1h, MuteSelection.oneHour),
      _MuteOption(l10n.mute4h, MuteSelection.fourHours),
      _MuteOption(l10n.muteUntil8AM, MuteSelection.until8AM()),
      _MuteOption(l10n.muteForever, MuteSelection.forever),
      if (widget.isMuted) _MuteOption(l10n.unmuteLabel, MuteSelection.unmute),
    ];

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      actionsPadding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      title: Row(
        children: [
          Expanded(
            child: Text(
              l10n.confirm,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            tooltip: l10n.close,
            icon: const Icon(Icons.close, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360, minWidth: 320),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.muteConfirmDesc,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            for (int i = 0; i < options.length; i++)
              _OptionRow(
                label: options[i].label,
                selected: _selectedIndex == i,
                onTap: () => setState(() => _selectedIndex = i),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.textPrimary,
            backgroundColor: AppColors.paneAltBg,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, options[_selectedIndex].selection),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.brandBlue,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          child: Text(l10n.agree),
        ),
      ],
    );
  }
}

class _MuteOption {
  final String label;
  final MuteSelection selection;
  const _MuteOption(this.label, this.selection);
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            // Radio custom — không dùng Material Radio để tránh kích thước
            // default lớn và để khớp style Zalo.
            _RadioCircle(selected: selected),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RadioCircle extends StatelessWidget {
  const _RadioCircle({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? AppColors.brandBlue : AppColors.textSecondary,
          width: 2,
        ),
      ),
      child: selected
          ? Center(
              child: Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.brandBlue,
                  shape: BoxShape.circle,
                ),
              ),
            )
          : null,
    );
  }
}
