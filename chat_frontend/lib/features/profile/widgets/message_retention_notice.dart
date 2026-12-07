import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/retention_policy_repository.dart';
import '../../../l10n/app_localizations.dart';

/// "Tin nhắn cũ hơn N ngày được tự động xoá" — minh bạch thời hạn lưu dữ liệu với
/// người dùng (feature 044). Không hiện gì khi công ty giữ tin vĩnh viễn.
class MessageRetentionNotice extends ConsumerWidget {
  const MessageRetentionNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = ref.watch(messageRetentionDaysProvider).valueOrNull ?? 0;
    if (days <= 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.auto_delete_outlined,
            size: 18,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.messageRetentionNotice(days),
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
