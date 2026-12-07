import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/user_facing_error.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../data/conversation_repository.dart';
import '../../state/conversations_notifier.dart';
import '../../../../l10n/app_localizations.dart';
import '../conversation_info_state.dart';

/// Hàng "Xóa lịch sử trò chuyện" (đỏ) trong panel thông tin hội thoại — tham
/// chiếu mục "Delete chat history" của Zalo. Xóa lịch sử CHỈ Ở PHÍA user hiện
/// tại; đối phương/thành viên khác không bị ảnh hưởng, tin mới sau đó vẫn hiển
/// thị. Dùng chung cho cả DM lẫn room.
///
/// [conversationId]: id hội thoại phía server. [chatCacheId]: khóa cache tin
/// nhắn phía client (peer.id cho DM, conversationId cho room).
class ClearChatHistoryTile extends StatelessWidget {
  const ClearChatHistoryTile({
    super.key,
    required this.conversationId,
    required this.chatCacheId,
  });

  final String conversationId;
  final String chatCacheId;

  Future<void> _confirmAndClear(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.clearChatHistoryTitle),
        content: Text(l10n.clearChatHistoryDesc),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancelCaps),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            child: Text(l10n.clearChatHistoryConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    // Lấy container trước khi await: sau đó widget có thể đã rời cây, không
    // còn tra được ProviderScope qua context nữa.
    final container = ProviderScope.containerOf(context, listen: false);
    final conversations = container.read(conversationsProvider.notifier);
    // Optimistic: reset preview trong danh sách hội thoại ngay. Các thiết bị
    // khác + màn chat đang mở sẽ đồng bộ qua realtime history_cleared.
    conversations.clearHistoryInMemory(conversationId);
    try {
      await container
          .read(conversationRepositoryProvider)
          .clearConversationHistory(
            conversationId: conversationId,
            chatCacheId: chatCacheId,
          );
    } catch (e) {
      // Server chưa dời mốc: kéo lại danh sách để preview vừa bị xoá lạc quan
      // hiện lại, và nói thật là chưa xoá được thay vì báo thành công.
      unawaited(conversations.triggerBackgroundSync());
      if (context.mounted) {
        showErrorToast(context, e, action: l10n.clearChatHistoryFailed);
      }
      return;
    }
    // Không chờ realtime history_cleared: số đếm và kho xem trước của panel
    // đang mở phải rỗng ngay khi người dùng vừa bấm xoá.
    for (final provider in infoPanelContentProviders(conversationId)) {
      container.invalidate(provider);
    }
    if (context.mounted) {
      AppToast.show(context, l10n.toastClearHistorySuccess);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final danger = Colors.red.shade700;
    return Container(
      color: Colors.white,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: () => _confirmAndClear(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 22, color: danger),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.clearChatHistoryMenu,
                  style: TextStyle(
                    fontSize: 16,
                    color: danger,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
