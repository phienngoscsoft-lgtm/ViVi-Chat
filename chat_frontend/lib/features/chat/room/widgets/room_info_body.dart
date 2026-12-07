import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../data/models/conversation_info.dart';
import '../../info/conversation_info_state.dart';
import '../../info/widgets/info_section.dart';
import '../../info/widgets/clear_chat_history_tile.dart';
import '../room_state.dart';
import 'room_info_header.dart';
import 'room_quick_actions.dart';
import '../../../../core/layout/responsive.dart';
import '../../info/conversation_info_panel.dart' show MobileStorageShortcut;

/// Feature 014 — Body của Info Panel khi đang xem ROOM.
class RoomInfoBody extends ConsumerWidget {
  const RoomInfoBody({
    super.key,
    required this.info,
    required this.conversationId,
    required this.mediaSection,
    required this.filesSection,
    required this.linksSection,
  });

  final ConversationInfo info;
  final String conversationId;

  final Widget mediaSection;
  final Widget filesSection;
  final Widget linksSection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final memberSectionKey = 'members:$conversationId';
    final expanded = ref.watch(sectionExpandedProvider(memberSectionKey));
    final isMobile = usesMobileUi(context);
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        RoomInfoHeader(info: info),
        const SizedBox(height: 4),
        RoomQuickActions(info: info),
        const SizedBox(height: 8),
        Container(
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  l10n.groupBoard,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.alarm, color: AppColors.textPrimary),
                title: Text(l10n.reminderBoard),
                trailing: const Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: Colors.grey,
                ),
                onTap: () =>
                    ref.read(reminderBoardOpenProvider.notifier).state = true,
              ),
              ListTile(
                leading: const Icon(
                  Icons.description_outlined,
                  color: AppColors.textPrimary,
                ),
                title: Text(l10n.pinnedNotesPolls),
                trailing: const Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: Colors.grey,
                ),
                onTap: () =>
                    ref.read(conversationBoardOpenProvider.notifier).state =
                        true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        InfoSection(
          title: l10n.groupMembers,
          icon: Icons.group_outlined,
          expanded: expanded,
          onToggle: () =>
              ref
                      .read(sectionExpandedProvider(memberSectionKey).notifier)
                      .state =
                  !expanded,
          child: _MembersSectionContent(info: info),
        ),
        if (isMobile)
          MobileStorageShortcut(
            conversationId: conversationId,
            peerId: info.conversationId,
            totalCount: info.mediaCount + info.fileCount + info.linkCount,
          )
        else ...[
          mediaSection,
          filesSection,
          linksSection,
        ],
        const SizedBox(height: 8),
        ClearChatHistoryTile(
          conversationId: conversationId,
          chatCacheId: conversationId,
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _MembersSectionContent extends ConsumerWidget {
  const _MembersSectionContent({required this.info});
  final ConversationInfo info;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = info.memberCount ?? (info.topMembers?.length ?? 0);
    // Theo Zalo: section expand chỉ hiển thị 1 row "N thành viên" (icon
    // người + count). Click row → mở subview RoomMembersListView trong cột
    // Info Panel (không push route fullscreen).
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () => ref.read(roomMembersListOpenProvider.notifier).state = true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        child: Row(
          children: [
            const Icon(
              Icons.group_outlined,
              size: 20,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.memberCount(total),
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: 20,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
