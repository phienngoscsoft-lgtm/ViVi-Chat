import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/widgets/app_toast.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import 'share_arrow_icon.dart';

/// Thanh hành động hiển thị NGAY TRÊN khung nhập tin (composer vẫn ở bên dưới)
/// khi user vào "chế độ chọn nhiều tin nhắn" — giống Zalo. Trái: nút thoát + số
/// đã chọn. Phải: copy, chia sẻ (forward), thu hồi, xoá-chỉ-mình.
class SelectionActionBar extends StatelessWidget {
  const SelectionActionBar({
    super.key,
    required this.selectedCount,
    required this.onExit,
    required this.onCopy,
    required this.onForward,
    required this.canRecall,
    required this.onRecall,
    required this.onDeleteForMe,
  });

  final int selectedCount;
  final VoidCallback onExit;

  /// Trả về toàn bộ text của các tin được chọn (parent ghép từ id list).
  final Future<String> Function() onCopy;

  /// US4 — Mở /forward với extra = danh sách tin đã chọn.
  final VoidCallback onForward;

  /// Chỉ bật nút "Thu hồi" khi TẤT CẢ tin đã chọn là của mình và chưa thu hồi
  /// (giống Zalo — nút mờ đi khi lẫn tin của người khác).
  final bool canRecall;
  final VoidCallback onRecall;
  final VoidCallback onDeleteForMe;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.brandBlueSoft,
        border: Border(
          top: BorderSide(color: AppColors.divider, width: 1),
          bottom: BorderSide(color: AppColors.divider, width: 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            IconButton(
              tooltip: l10n.exitSelectionMode,
              icon: const Icon(Icons.close),
              color: AppColors.textPrimary,
              onPressed: onExit,
            ),
            Text(
              l10n.selectedMessagesCount(selectedCount),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: l10n.copySelected,
              icon: const Icon(Icons.copy_outlined),
              color: selectedCount == 0
                  ? AppColors.textSecondary
                  : AppColors.textPrimary,
              onPressed: selectedCount == 0
                  ? null
                  : () async {
                      final joined = await onCopy();
                      await Clipboard.setData(ClipboardData(text: joined));
                      if (context.mounted) {
                        AppToast.show(
                          context,
                          l10n.copiedMessagesCount(selectedCount),
                        );
                      }
                    },
            ),
            IconButton(
              tooltip: l10n.shareSelected,
              icon: const ShareArrowIcon(),
              color: selectedCount == 0
                  ? AppColors.textSecondary
                  : AppColors.textPrimary,
              onPressed: selectedCount == 0 ? null : onForward,
            ),
            IconButton(
              tooltip: l10n.recallSelected,
              icon: const Icon(Icons.undo),
              color: (selectedCount == 0 || !canRecall)
                  ? AppColors.textSecondary
                  : AppColors.textPrimary,
              onPressed: (selectedCount == 0 || !canRecall) ? null : onRecall,
            ),
            IconButton(
              tooltip: l10n.deleteForYou,
              icon: const Icon(Icons.delete_outline),
              color: selectedCount == 0
                  ? AppColors.textSecondary
                  : Colors.red.shade600,
              onPressed: selectedCount == 0 ? null : onDeleteForMe,
            ),
          ],
        ),
      ),
    );
  }
}
