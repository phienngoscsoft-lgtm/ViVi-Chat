import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Vạch ngăn "Tin nhắn chưa đọc" chèn ngay phía trên tin chưa đọc đầu tiên
/// khi mở một hội thoại có tin chưa đọc — giống Zalo/Messenger. Giúp người
/// dùng nhận ra ranh giới giữa phần đã đọc (phía trên) và phần mới (phía dưới).
class UnreadDivider extends StatelessWidget {
  const UnreadDivider({super.key, required this.count});

  /// Số tin chưa đọc, dùng cho nhãn. <= 0 → chỉ hiện chữ "Tin nhắn chưa đọc".
  final int count;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final label = count > 0
        ? l10n.unreadMessagesCount(count)
        : l10n.unreadMessagesLabel;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          const Expanded(
            child: Divider(color: AppColors.brandBlue, thickness: 0.7),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.brandBlue,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Expanded(
            child: Divider(color: AppColors.brandBlue, thickness: 0.7),
          ),
        ],
      ),
    );
  }
}
