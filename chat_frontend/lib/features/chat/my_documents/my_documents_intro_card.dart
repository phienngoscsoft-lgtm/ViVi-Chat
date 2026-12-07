import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/conversation_repository.dart';
import '../state/conversations_notifier.dart';
import 'my_documents_identity.dart';
import '../../../core/errors/user_facing_error.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 030 (FR-022, FR-023) — Thẻ giới thiệu ở đầu dòng thời gian kho.
///
/// Hiển thị **kể cả khi kho đã có nội dung**: tần suất mở kho thấp nên mỗi lần
/// vào lại là một lần nhắc công dụng. Nút ghim nằm ngay trong thẻ vì vấn đề lớn
/// nhất của kho trên điện thoại là bị chìm trong danh sách trò chuyện — giải
/// thích và cách khắc phục phải ở cùng một chỗ.
class MyDocumentsIntroCard extends ConsumerWidget {
  const MyDocumentsIntroCard({super.key, required this.conversationId});

  final String conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Kho vừa tạo có thể chưa kịp vào danh sách — coi như chưa ghim để nút vẫn
    // hiện, bấm vào là ghim thật.
    final isPinned =
        (ref.watch(conversationsProvider).valueOrNull ?? const [])
            .where((c) => c.conversationId == conversationId)
            .firstOrNull
            ?.isPinned ??
        false;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: MyDocumentsIdentity.accent.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(
              MyDocumentsIdentity.icon,
              size: 32,
              color: MyDocumentsIdentity.accent,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            AppLocalizations.of(context)!.myDocumentsIntroTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            AppLocalizations.of(context)!.myDocumentsIntroBody,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: AppColors.textSecondary,
            ),
          ),
          if (!isPinned) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => _pin(context, ref),
                style: TextButton.styleFrom(
                  backgroundColor: MyDocumentsIdentity.accent.withValues(
                    alpha: 0.10,
                  ),
                  foregroundColor: MyDocumentsIdentity.accent,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                child: const Text(
                  'Ghim My Documents',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pin(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(conversationRepositoryProvider)
          .pinConversation(conversationId, true);
      ref
          .read(conversationsProvider.notifier)
          .togglePinInMemory(conversationId, true);
      if (context.mounted)
        AppToast.show(context, AppLocalizations.of(context)!.myDocumentsPinned);
    } catch (e) {
      if (context.mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.pinFailedAction,
        );
    }
  }
}
