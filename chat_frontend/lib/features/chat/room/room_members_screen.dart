import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/room_repository.dart';
import '../../../data/models/conversation_info.dart';
import '../../../data/models/room.dart';
import 'room_state.dart';
import '../info/conversation_info_state.dart';
import '../state/conversations_notifier.dart';
import '../widgets/avatar_with_presence.dart';
import 'widgets/room_manage_sheet.dart';
import '../../../core/errors/user_facing_error.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 014 US2 — Screen full danh sách thành viên nhóm.
/// Admin tap row → bottom sheet {Promote/Demote, Kick}. Mọi role tap chính
/// mình → option "Rời nhóm". Header có nút "+ Thêm" cho admin (push route
/// add).
class RoomMembersScreen extends ConsumerWidget {
  const RoomMembersScreen({super.key, required this.roomId});
  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomAsync = ref.watch(roomInfoProvider(roomId));
    final membersAsync = ref.watch(roomMembersProvider(roomId));
    final info = ref.watch(conversationInfoProvider(roomId)).valueOrNull;
    return Scaffold(
      appBar: AppBar(
        title: roomAsync.maybeWhen(
          data: (r) => Text(
            AppLocalizations.of(context)!.membersWithCount(r.memberCount),
          ),
          orElse: () => Text(AppLocalizations.of(context)!.members),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        actions: [
          // Feature 037 — mọi thành viên thêm được người (FR-024).
          IconButton(
            icon: const Icon(Icons.person_add_outlined),
            tooltip: AppLocalizations.of(context)!.addMember,
            onPressed: () => context.push('/rooms/$roomId/members/add'),
          ),
        ],
      ),
      body: membersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorView(
          error: friendlyErrorMessage(e),
          onRetry: () => ref.invalidate(roomMembersProvider(roomId)),
        ),
        data: (members) =>
            _MembersList(roomId: roomId, members: members, info: info),
      ),
    );
  }
}

class _MembersList extends ConsumerStatefulWidget {
  const _MembersList({
    required this.roomId,
    required this.members,
    required this.info,
  });

  final String roomId;
  final List<RoomMember> members;

  /// Null khi thông tin nhóm chưa tải xong — lúc đó chưa biết vai trò nên
  /// không mở thao tác nào.
  final ConversationInfo? info;

  @override
  ConsumerState<_MembersList> createState() => _MembersListState();
}

class _MembersListState extends ConsumerState<_MembersList> {
  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: widget.members.length,
      itemBuilder: (_, i) {
        final m = widget.members[i];
        return _MemberRow(member: m, onTap: () => _showActionsFor(m));
      },
    );
  }

  Future<void> _showActionsFor(RoomMember member) async {
    // Chỉ mở khi được tác động lên người này — trước đây mọi quản trị viên đều
    // thấy "Xoá khỏi nhóm" trên cả trưởng nhóm, bấm vào chỉ nhận 403. Chạm vào
    // chính mình chưa làm gì (sẽ thêm "Rời nhóm" sau).
    if (!(widget.info?.canManageMember(member) ?? false)) return;
    final action = await showDialog<_MemberAction>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.54),
      builder: (_) => Dialog(
        backgroundColor: AppColors.paneBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        elevation: 16,
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: _MemberActionsSheet(member: member),
        ),
      ),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case _MemberAction.promote:
        await _runChangeRole(member, 'admin');
      case _MemberAction.demote:
        await _runChangeRole(member, 'member');
      case _MemberAction.kick:
        await _runKick(member);
    }
  }

  Future<void> _runChangeRole(RoomMember m, String newRole) async {
    try {
      await ref
          .read(roomRepositoryProvider)
          .changeMemberRole(widget.roomId, m.userId, newRole);
      ref.invalidate(roomMembersProvider(widget.roomId));
      ref.invalidate(roomInfoProvider(widget.roomId));
      if (mounted) {
        AppToast.show(
          context,
          newRole == 'admin'
              ? AppLocalizations.of(context)!.promotedToAdmin(m.displayName)
              : AppLocalizations.of(context)!.demotedToMember(m.displayName),
        );
      }
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.changeRoleFailedAction,
        );
    }
  }

  Future<void> _runKick(RoomMember m) async {
    final ok = await showRoomConfirmDialog(
      context,
      title: AppLocalizations.of(context)!.removeFromGroup,
      message: AppLocalizations.of(context)!.removeMemberConfirm(m.displayName),
      confirmLabel: AppLocalizations.of(context)!.remove,
    );
    if (!ok || !mounted) return;
    try {
      await ref
          .read(roomRepositoryProvider)
          .kickRoomMember(widget.roomId, m.userId);
      ref.invalidate(roomMembersProvider(widget.roomId));
      ref.invalidate(roomInfoProvider(widget.roomId));
      ref.invalidate(conversationInfoProvider(widget.roomId));
      ref.read(conversationsProvider.notifier).triggerBackgroundSync();
      if (mounted) {
        AppToast.show(
          context,
          AppLocalizations.of(context)!.memberRemoved(m.displayName),
        );
      }
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.removeFailedAction,
        );
    }
  }
}

enum _MemberAction { promote, demote, kick }

class _MemberActionsSheet extends StatelessWidget {
  const _MemberActionsSheet({required this.member});
  final RoomMember member;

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
                    member.displayName,
                    style: const TextStyle(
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
          if (member.isAdmin)
            _SheetAction(
              icon: Icons.arrow_downward,
              label: AppLocalizations.of(context)!.demoteToMember,
              onTap: () => Navigator.pop(context, _MemberAction.demote),
            )
          else
            _SheetAction(
              icon: Icons.shield_outlined,
              label: AppLocalizations.of(context)!.promoteToAdminLabel,
              onTap: () => Navigator.pop(context, _MemberAction.promote),
            ),
          _SheetAction(
            icon: Icons.person_remove_outlined,
            label: AppLocalizations.of(context)!.removeFromGroup,
            danger: true,
            onTap: () => Navigator.pop(context, _MemberAction.kick),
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

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.onTap});
  final RoomMember member;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (member.isAdmin)
                    Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Text(
                        AppLocalizations.of(context)!.administrator,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.brandBlue,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    )
                  else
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
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});
  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(error, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onRetry,
              child: Text(AppLocalizations.of(context)!.retry),
            ),
          ],
        ),
      ),
    );
  }
}
