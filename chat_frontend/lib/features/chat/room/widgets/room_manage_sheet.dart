import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';

/// Feature 014 US2 — Bottom sheet "Quản lý nhóm" (admin only) gồm các
/// action lifecycle nhóm: Đổi tên / Rời nhóm / Xoá nhóm.
///
/// Trả [RoomManageAction] qua Navigator.pop; null khi user huỷ.
enum RoomManageAction { rename, leave, delete }

Future<RoomManageAction?> showRoomManageSheet(
  BuildContext context, {
  required bool amIAdmin,
}) {
  return showDialog<RoomManageAction>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.54),
    builder: (_) => Dialog(
      backgroundColor: AppColors.paneBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      elevation: 16,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: _ManageSheet(amIAdmin: amIAdmin),
      ),
    ),
  );
}

class _ManageSheet extends StatelessWidget {
  const _ManageSheet({required this.amIAdmin});
  final bool amIAdmin;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)!.manageGroup,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.pop(context),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (amIAdmin) ...[
            _SheetAction(
              icon: Icons.edit_outlined,
              label: AppLocalizations.of(context)!.renameGroup,
              onTap: () => Navigator.pop(context, RoomManageAction.rename),
            ),
            _SheetAction(
              icon: Icons.delete_outline,
              label: AppLocalizations.of(context)!.deleteGroup,
              danger: true,
              onTap: () => Navigator.pop(context, RoomManageAction.delete),
            ),
            const Divider(height: 1),
          ],
          _SheetAction(
            icon: Icons.logout,
            label: AppLocalizations.of(context)!.leaveRoom,
            danger: true,
            onTap: () => Navigator.pop(context, RoomManageAction.leave),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.unreadRed : AppColors.textPrimary;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 16),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog confirm xoá / rời nhóm. Trả true nếu user confirm.
///
/// [cancelLabel] để đổi được nhãn nút từ chối: với thao tác không hoàn tác
/// (giải tán nhóm) thì "Không" trả lời đúng câu hỏi đang hỏi, còn "Hủy" dễ bị
/// đọc nhầm thành "huỷ nhóm".
Future<bool> showRoomConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String? cancelLabel,
  bool danger = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      content: Text(message, style: const TextStyle(fontSize: 14)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.textPrimary,
            backgroundColor: AppColors.paneAltBg,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          child: Text(cancelLabel ?? AppLocalizations.of(context)!.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(
            backgroundColor: danger ? AppColors.unreadRed : AppColors.brandBlue,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}
