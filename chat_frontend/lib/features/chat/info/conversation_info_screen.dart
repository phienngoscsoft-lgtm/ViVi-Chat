import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/conversation_repository.dart';
import '../state/conversations_notifier.dart';
import '../../../data/models/conversation_info.dart';
import '../../../l10n/app_localizations.dart';
import '../room/room_state.dart';
import 'conversation_info_panel.dart';

/// Route fullscreen cho mobile (<1024 px) khi user push `/chat/:peerId/info`.
/// Trên web wide, panel hiển thị side-by-side trong chat_shell (không dùng
/// route này).
///
/// Vì panel cần conversationId mà mobile chỉ có peerId, screen này gọi
/// `GET /api/chat/dm/{peerId}/info` (alias trả ConversationInfo, do
/// ConversationInfoService share cùng method) để lấy conversationId rồi
/// render panel.
class ConversationInfoScreen extends ConsumerWidget {
  const ConversationInfoScreen({super.key, required this.peerId});

  final String peerId;

  Future<ConversationInfo> _resolveInfo(WidgetRef ref, String peerId) async {
    final repo = ref.read(conversationRepositoryProvider);
    if (peerId.startsWith('c_')) {
      final cached = await repo.getCachedConversationInfo(peerId);
      if (cached != null) return cached;
      return repo.getConversationInfo(peerId);
    } else {
      final cached = await repo.getCachedConversationInfoByPeer(peerId);
      if (cached != null) return cached;
      return repo.getConversationInfoByPeer(peerId);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final manageOpen = ref.watch(roomManageOpenProvider);
    final membersListOpen = ref.watch(roomMembersListOpenProvider);
    final leadersOpen = ref.watch(roomLeadersOpenProvider);
    final blockedOpen = ref.watch(roomBlockedOpenProvider);
    final joinRequestsOpen = ref.watch(roomJoinRequestsOpenProvider);
    final inSubview =
        manageOpen ||
        membersListOpen ||
        leadersOpen ||
        blockedOpen ||
        joinRequestsOpen;

    // 1. Thử giải quyết conversationId trực tiếp từ danh sách hội thoại trong RAM
    final resolvedConversationId = () {
      if (peerId.startsWith('c_')) {
        return peerId;
      }
      final conversations = ref.watch(conversationsProvider).valueOrNull;
      if (conversations != null) {
        for (final c in conversations) {
          if (c.type == 'dm' && c.peer?.id == peerId) {
            return c.conversationId;
          }
        }
      }
      return null;
    }();

    return Scaffold(
      appBar: inSubview
          ? null
          : AppBar(
              title: const Text(
                'Options',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 18,
                ),
              ),
              backgroundColor: AppColors.brandBlue,
              iconTheme: const IconThemeData(color: Colors.white),
              elevation: 0,
            ),
      body: SafeArea(
        top: inSubview,
        child: resolvedConversationId != null
            ? ConversationInfoPanel(
                conversationId: resolvedConversationId,
                peerId: peerId,
              )
            : FutureBuilder<ConversationInfo>(
                future: _resolveInfo(ref, peerId),
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError || snapshot.data == null) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          l10n.errLoadConversation(snapshot.error ?? "unknown"),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }
                  return ConversationInfoPanel(
                    conversationId: snapshot.data!.conversationId,
                    peerId: peerId,
                  );
                },
              ),
      ),
    );
  }
}
