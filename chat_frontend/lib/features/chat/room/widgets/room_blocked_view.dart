import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../data/models/blocked_member.dart';
import '../../../../data/models/conversation_info.dart';
import '../../../../data/models/room.dart';
import '../../../../data/room_repository.dart';
import '../../../../services/auth_storage.dart';
import '../../info/conversation_info_state.dart';
import '../../state/conversations_notifier.dart';
import '../../widgets/avatar_with_presence.dart';
import '../room_state.dart';
import 'room_manage_sheet.dart';
import '../../../../core/errors/user_facing_error.dart';
import '../../../../l10n/app_localizations.dart';

/// Subview "Chặn khỏi nhóm" — mở từ mục cùng tên trong màn Quản lý nhóm.
class RoomBlockedView extends ConsumerWidget {
  const RoomBlockedView({super.key, required this.info});

  final ConversationInfo info;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomId = info.conversationId;
    final blockedAsync = ref.watch(roomBlockedMembersProvider(roomId));

    return Container(
      color: AppColors.paneBg,
      child: Column(
        children: [
          _Header(
            onBack: () =>
                ref.read(roomBlockedOpenProvider.notifier).state = false,
          ),
          Expanded(
            child: blockedAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _ErrorView(
                error: error,
                onRetry: () =>
                    ref.invalidate(roomBlockedMembersProvider(roomId)),
              ),
              data: (blockedMembers) => _BlockedBody(
                roomId: roomId,
                info: info,
                blockedMembers: blockedMembers,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      decoration: const BoxDecoration(
        color: AppColors.paneBg,
        border: Border(bottom: BorderSide(color: AppColors.divider, width: 1)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          IconButton(
            tooltip: AppLocalizations.of(context)!.back,
            icon: const Icon(Icons.arrow_back, size: 22),
            onPressed: onBack,
          ),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.blockFromGroup,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 48), // Cân bằng không gian với nút back
        ],
      ),
    );
  }
}

class _BlockedBody extends ConsumerWidget {
  const _BlockedBody({
    required this.roomId,
    required this.info,
    required this.blockedMembers,
  });

  final String roomId;
  final ConversationInfo info;
  final List<BlockedMember> blockedMembers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final amIAdmin = info.amIAdmin;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        children: [
          if (blockedMembers.isEmpty) ...[
            const SizedBox(height: 32),
            // Custom Lock/Person Icon Matching Mockup
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                Icon(
                  Icons.person_outline_rounded,
                  size: 96,
                  color: AppColors.textSecondary.withOpacity(0.35),
                ),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: AppColors.paneBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 32,
                    color: AppColors.textSecondary.withOpacity(0.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
          Text(
            AppLocalizations.of(context)!.blockedExplanation,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: AppColors.textSecondary.withOpacity(0.9),
            ),
          ),
          const SizedBox(height: 24),
          if (amIAdmin)
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.danger.withOpacity(0.08),
                  foregroundColor: AppColors.danger,
                  elevation: 0,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => _openSelectMemberToBlock(context, ref),
                child: Text(
                  AppLocalizations.of(context)!.addToBlockList,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          if (blockedMembers.isNotEmpty) ...[
            const SizedBox(height: 32),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                AppLocalizations.of(
                  context,
                )!.blockedListCount(blockedMembers.length),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColors.divider),
            for (final member in blockedMembers)
              _BlockedMemberRow(
                member: member,
                amIAdmin: amIAdmin,
                onUnblock: () => _unblockMember(context, ref, member),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _openSelectMemberToBlock(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final members = await ref
        .read(roomRepositoryProvider)
        .listRoomMembers(roomId);
    final currentUserId = ref.read(myUserIdProvider).valueOrNull;

    // Không thể chặn chính mình, trưởng nhóm, hoặc phó nhóm khác (nếu người
    // dùng là phó nhóm).
    final eligibleMembers = members
        .where((m) => m.userId != currentUserId && info.canManageMember(m))
        .toList();

    if (eligibleMembers.isEmpty) {
      AppToast.show(context, AppLocalizations.of(context)!.noMembersToBlock);
      return;
    }

    final selectedUserId = await showDialog<String>(
      context: context,
      builder: (ctx) => BlockMemberDialog(members: eligibleMembers),
    );

    if (selectedUserId == null || !context.mounted) return;

    final targetMember = members.firstWhere((m) => m.userId == selectedUserId);

    final ok = await showRoomConfirmDialog(
      context,
      title: AppLocalizations.of(context)!.blockFromGroup,
      message: AppLocalizations.of(
        context,
      )!.blockMemberConfirm(targetMember.displayName),
      confirmLabel: AppLocalizations.of(context)!.block,
      danger: true,
    );

    if (!ok || !context.mounted) return;

    try {
      await ref
          .read(roomRepositoryProvider)
          .blockMember(roomId, selectedUserId);
      ref.invalidate(roomBlockedMembersProvider(roomId));
      ref.invalidate(roomMembersProvider(roomId));
      ref.invalidate(conversationInfoProvider(roomId));
      ref.read(conversationsProvider.notifier).triggerBackgroundSync();
      if (!context.mounted) return;
      AppToast.show(
        context,
        AppLocalizations.of(context)!.memberBlocked(targetMember.displayName),
      );
    } catch (e) {
      if (context.mounted) {
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.blockFailed,
        );
      }
    }
  }

  Future<void> _unblockMember(
    BuildContext context,
    WidgetRef ref,
    BlockedMember member,
  ) async {
    final ok = await showRoomConfirmDialog(
      context,
      title: AppLocalizations.of(context)!.unblockMember,
      message: AppLocalizations.of(context)!.unblockConfirm(member.displayName),
      confirmLabel: AppLocalizations.of(context)!.unblock,
    );

    if (!ok || !context.mounted) return;

    try {
      await ref
          .read(roomRepositoryProvider)
          .unblockMember(roomId, member.userId);
      ref.invalidate(roomBlockedMembersProvider(roomId));
      if (!context.mounted) return;
      AppToast.show(
        context,
        AppLocalizations.of(context)!.memberUnblocked(member.displayName),
      );
    } catch (e) {
      if (context.mounted) {
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.unblockFailed,
        );
      }
    }
  }
}

class _BlockedMemberRow extends StatelessWidget {
  const _BlockedMemberRow({
    required this.member,
    required this.amIAdmin,
    required this.onUnblock,
  });

  final BlockedMember member;
  final bool amIAdmin;
  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.divider, width: 0.5),
        ),
      ),
      child: Row(
        children: [
          AvatarWithPresence(
            displayName: member.displayName,
            seed: member.userId,
            avatar: member.avatar,
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.displayName,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  '@${member.username}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (amIAdmin)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.divider),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              onPressed: onUnblock,
              child: Text(
                AppLocalizations.of(context)!.unblock,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class BlockMemberDialog extends StatefulWidget {
  const BlockMemberDialog({super.key, required this.members});

  final List<RoomMember> members;

  @override
  State<BlockMemberDialog> createState() => _BlockMemberDialogState();
}

class _BlockMemberDialogState extends State<BlockMemberDialog> {
  final TextEditingController _searchController = TextEditingController();
  String? _selectedUserId;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim().toLowerCase();
    final filteredMembers = widget.members.where((m) {
      if (query.isEmpty) return true;
      return m.displayName.toLowerCase().contains(query) ||
          m.username.toLowerCase().contains(query);
    }).toList();

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      backgroundColor: AppColors.paneBg,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 580),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context)!.addToBlockList,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close,
                      size: 22,
                      color: AppColors.textSecondary,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.divider),

            // Search Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.divider),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.search,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: AppLocalizations.of(context)!.searchMembers,
                          hintStyle: TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    if (_searchController.text.isNotEmpty)
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            setState(() {});
                          },
                          child: const Icon(
                            Icons.close,
                            size: 16,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // Member List
            Expanded(
              child: filteredMembers.isEmpty
                  ? Center(
                      child: Text(
                        AppLocalizations.of(context)!.noMatchingMembers,
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: filteredMembers.length,
                      itemBuilder: (context, index) {
                        final member = filteredMembers[index];
                        final isSelected = _selectedUserId == member.userId;
                        return InkWell(
                          mouseCursor: WidgetStateMouseCursor.clickable,
                          onTap: () {
                            setState(() {
                              _selectedUserId = isSelected
                                  ? null
                                  : member.userId;
                            });
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                // Radio Circle
                                Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isSelected
                                          ? AppColors.brandBlue
                                          : AppColors.textSecondary.withOpacity(
                                              0.4,
                                            ),
                                      width: isSelected ? 6 : 1.5,
                                    ),
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                AvatarWithPresence(
                                  displayName: member.displayName,
                                  seed: member.userId,
                                  avatar: member.avatar,
                                  size: 36,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    member.displayName,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),

            // Footer / Action Bar
            const Divider(height: 1, color: AppColors.divider),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: const Color(0xFFEDF0F3),
                      foregroundColor: AppColors.textPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      AppLocalizations.of(context)!.cancel,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _selectedUserId != null
                          ? AppColors.brandBlue
                          : const Color(0xFFA0C4FF),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: _selectedUserId != null
                        ? () => Navigator.of(context).pop(_selectedUserId)
                        : null,
                    child: Text(
                      AppLocalizations.of(context)!.blockMember,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            AppLocalizations.of(
              context,
            )!.loadListFailed(friendlyErrorMessage(error)),
            style: const TextStyle(color: AppColors.danger),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: onRetry,
            child: Text(AppLocalizations.of(context)!.retry),
          ),
        ],
      ),
    );
  }
}
