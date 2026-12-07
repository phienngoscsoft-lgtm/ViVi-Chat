import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Khung "đang trả lời" gắn ngay trên ô soạn tin. Hiển thị tên người được
/// quote + trích đoạn 1 dòng, kèm "X" để huỷ.
class ReplyPreview extends StatelessWidget {
  const ReplyPreview({
    super.key,
    required this.senderName,
    required this.previewText,
    required this.onCancel,
  });

  final String senderName;
  final String previewText;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.paneAltBg,
        border: Border(
          top: BorderSide(color: AppColors.divider, width: 1),
          left: BorderSide(color: AppColors.brandBlue, width: 3),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
      child: Row(
        children: [
          const Icon(
            Icons.format_quote_outlined,
            size: 16,
            color: AppColors.brandBlue,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.replyingTo(senderName),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.brandBlueDark,
                  ),
                ),
                Text(
                  previewText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: l10n.cancelReply,
            icon: const Icon(Icons.close, size: 18),
            splashRadius: 16,
            color: AppColors.textSecondary,
            onPressed: onCancel,
          ),
        ],
      ),
    );
  }
}
