import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../data/room_repository.dart';
import '../../state/conversations_notifier.dart';
import '../../../../data/models/conversation_info.dart';
import '../../../../data/models/room.dart';
import '../../../../services/auth_storage.dart';
import '../../info/conversation_info_state.dart';
import '../room_state.dart';
import '../../state/user_presence_state.dart';
import '../../../profile/peer_profile_dialog.dart';
import '../../widgets/avatar_with_presence.dart';
import 'room_manage_sheet.dart';
import 'room_transfer_ownership_dialog.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../core/errors/user_facing_error.dart';

/// Feature 014 US2 — Subview "Danh sách thành viên" render TRONG cột Info
/// Panel (cột 4), KHÔNG phải route fullscreen. Pattern giống Zalo:
/// - Header: ← back + "Thành viên" centered
/// - Button "Thêm thành viên" full width xám (mọi thành viên — 037)
/// - "Danh sách thành viên (N)" + nút "..." (sort/filter — stub)
/// - List members với badge "Trưởng nhóm" cho admin + "Bạn" cho viewer
/// - Mỗi row có nút "..." trailing (admin) → bottom sheet promote/demote/kick
class RoomMembersListView extends ConsumerStatefulWidget {
  const RoomMembersListView({super.key, required this.info});
  final ConversationInfo info;

  @override
  ConsumerState<RoomMembersListView> createState() =>
      _RoomMembersListViewState();
}

class _RoomMembersListViewState extends ConsumerState<RoomMembersListView> {
  String? _myUserId;

  @override
  void initState() {
    super.initState();
    _loadMyId();
  }

  Future<void> _loadMyId() async {
    final id = await ref.read(authStorageProvider).readUserId();
    if (!mounted) return;
    setState(() => _myUserId = id);
  }

  void _close() => ref.read(roomMembersListOpenProvider.notifier).state = false;

  @override
  Widget build(BuildContext context) {
    final membersAsync = ref.watch(
      roomMembersProvider(widget.info.conversationId),
    );

    return Container(
      color: AppColors.paneBg,
      child: Column(
        children: [
          _Header(onBack: _close),
          _AddMemberButton(roomId: widget.info.conversationId),
          Expanded(
            child: membersAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    AppLocalizations.of(
                      context,
                    )!.failedToLoad(friendlyErrorMessage(e)),
                    style: const TextStyle(color: AppColors.unreadRed),
                  ),
                ),
              ),
              data: (members) => _MembersList(
                info: widget.info,
                members: members,
                myUserId: _myUserId,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Header back + title
// ═══════════════════════════════════════════════════════════════════════════

class _Header extends StatelessWidget {
  const _Header({required this.onBack});
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
            tooltip: l10n.back,
            icon: const Icon(Icons.arrow_back, size: 22),
            onPressed: onBack,
          ),
          Expanded(
            child: Text(
              l10n.members,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Add member button (admin only)
// ═══════════════════════════════════════════════════════════════════════════

class _AddMemberButton extends StatelessWidget {
  const _AddMemberButton({required this.roomId});
  final String roomId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: () => context.push('/rooms/$roomId/members/add'),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.paneAltBg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.person_add_outlined, size: 18),
              const SizedBox(width: 8),
              Text(
                l10n.addMember,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Members list
// ═══════════════════════════════════════════════════════════════════════════

class _MembersList extends ConsumerStatefulWidget {
  const _MembersList({
    required this.info,
    required this.members,
    required this.myUserId,
  });

  final ConversationInfo info;
  final List<RoomMember> members;
  final String? myUserId;

  String get roomId => info.conversationId;

  @override
  ConsumerState<_MembersList> createState() => _MembersListStateInline();
}

class _MembersListStateInline extends ConsumerState<_MembersList> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListView(
      padding: const EdgeInsets.only(top: 12),
      children: [
        // Header section: "Danh sách thành viên (N)" + nút "..."
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.membersListWithCount(widget.members.length),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              _HeaderMoreMenu(
                roomId: widget.roomId,
                memberIds: widget.members
                    .where(
                      (m) =>
                          widget.myUserId == null ||
                          m.userId != widget.myUserId,
                    )
                    .map((m) => m.userId)
                    .toList(),
              ),
            ],
          ),
        ),
        for (final m in widget.members)
          _MemberRow(
            roomId: widget.roomId,
            member: m,
            isMe: widget.myUserId != null && m.userId == widget.myUserId,
            isOwner: m.userId == widget.info.createdBy,
            canManage: widget.info.canManageMember(m),
          ),
        const SizedBox(height: 16),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Member row
// ═══════════════════════════════════════════════════════════════════════════

class _MemberRow extends ConsumerWidget {
  const _MemberRow({
    required this.roomId,
    required this.member,
    required this.isMe,
    required this.isOwner,
    required this.canManage,
  });

  final String roomId;
  final RoomMember member;
  final bool isMe;

  /// True nếu member này là creator của nhóm = "Trưởng nhóm" (1 người duy
  /// nhất). Member khác có role=admin → "Phó nhóm".
  final bool isOwner;

  /// Người dùng được mời ra / đổi vai trò người này — xem
  /// [ConversationInfo.canManageMember].
  final bool canManage;

  /// Hiển thị nút "...": dòng của chính mình luôn có ("Rời nhóm"); dòng người
  /// khác chỉ có khi được tác động lên họ (Promote/Demote + Kick).
  bool get _showActions => isMe || canManage;

  String? _roleLabel(AppLocalizations l10n) {
    if (isOwner) return l10n.groupOwner;
    if (member.isAdmin) return l10n.groupAdmin;
    return null;
  }

  /// Tài khoản bị khoá lấn lên chức danh ở dòng phụ: người đọc danh sách cần
  /// biết "nhắn cho người này cũng vô ích" trước khi cần biết họ là phó nhóm.
  bool get _isDeactivated => !member.active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final roleLabel = _roleLabel(l10n);
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () => PeerProfileDialog.show(context, peerId: member.userId),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            AvatarWithPresence(
              displayName: member.displayName,
              seed: member.userId,
              avatar: member.avatar,
              size: 40,
              isOnline: ref.watch(
                userPresenceProvider.select(
                  (presence) => presence.isOnline(member.userId),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isMe ? l10n.you : member.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _isDeactivated
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                    ),
                  ),
                  if (_isDeactivated)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.lock_person_outlined,
                            size: 12,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            l10n.memberDeactivated,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (roleLabel != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        children: [
                          Icon(
                            isOwner ? Icons.key : Icons.shield_outlined,
                            size: 12,
                            color: AppColors.brandBlue,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            roleLabel,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '@${member.username}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_showActions)
              _MemberRowMenu(roomId: roomId, member: member, isMe: isMe),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// PopupMenu "..." trên mỗi member row — thay 2 bottom sheet cũ.
// Style đồng nhất với "Copy nhóm" header menu.
// ═══════════════════════════════════════════════════════════════════════════

class _MemberRowMenu extends ConsumerWidget {
  const _MemberRowMenu({
    required this.roomId,
    required this.member,
    required this.isMe,
  });

  final String roomId;
  final RoomMember member;
  final bool isMe;

  Future<void> _onSelected(
    BuildContext context,
    WidgetRef ref,
    String value,
  ) async {
    switch (value) {
      case 'leave':
        await _runLeaveSelf(context, ref);
      case 'promote':
        await _runChangeRole(context, ref, 'admin');
      case 'demote':
        await _runChangeRole(context, ref, 'member');
      case 'kick':
        await _runKick(context, ref);
    }
  }

  // ─── Handlers ────────────────────────────────────────────────────────

  Future<void> _runLeaveSelf(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final info = ref.read(conversationInfoProvider(roomId)).asData?.value;
    final amIOwner = info?.amIOwner ?? false;
    if (amIOwner && info != null) {
      final newOwnerId = await showRoomTransferOwnershipDialog(
        context,
        info: info,
      );
      if (newOwnerId == null || !context.mounted) return;
      final ok = await showRoomConfirmDialog(
        context,
        title: l10n.transferOwnershipAndLeave,
        message: l10n.transferOwnershipAndLeaveConfirm,
        confirmLabel: l10n.leaveRoom,
      );
      if (!ok || !context.mounted) return;
      try {
        await ref
            .read(roomRepositoryProvider)
            .transferRoomOwnership(roomId, newOwnerId);
      } catch (e) {
        if (context.mounted) {
          AppToast.show(
            context,
            l10n.transferOwnershipFailed(friendlyErrorMessage(e)),
          );
        }
        return;
      }
      if (!context.mounted) return;
      await _doLeave(context, ref);
      return;
    }
    final ok = await showRoomConfirmDialog(
      context,
      title: l10n.leaveRoom,
      message: l10n.leaveRoomConfirm,
      confirmLabel: l10n.leaveRoom,
    );
    if (!ok || !context.mounted) return;
    await _doLeave(context, ref);
  }

  Future<void> _doLeave(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      await ref.read(roomRepositoryProvider).leaveRoom(roomId);
      ref.read(conversationsProvider.notifier).triggerBackgroundSync();
      if (!context.mounted) return;
      AppToast.show(context, l10n.leftRoomToast);
      ref.read(roomMembersListOpenProvider.notifier).state = false;
      context.go('/conversations');
    } catch (e) {
      if (context.mounted) {
        AppToast.show(context, l10n.leaveRoomFailed(friendlyErrorMessage(e)));
      }
    }
  }

  Future<void> _runChangeRole(
    BuildContext context,
    WidgetRef ref,
    String newRole,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      await ref
          .read(roomRepositoryProvider)
          .changeMemberRole(roomId, member.userId, newRole);
      ref.invalidate(roomMembersProvider(roomId));
      ref.invalidate(roomInfoProvider(roomId));
      ref.read(conversationsProvider.notifier).triggerBackgroundSync();
      ref.invalidate(conversationInfoProvider(roomId));
      if (context.mounted) {
        AppToast.show(
          context,
          newRole == 'admin'
              ? l10n.promotedToAdminToast(member.displayName)
              : l10n.demotedToMemberToast(member.displayName),
        );
      }
    } catch (e) {
      if (context.mounted) {
        AppToast.show(context, l10n.changeRoleFailed(friendlyErrorMessage(e)));
      }
    }
  }

  Future<void> _runKick(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showRoomConfirmDialog(
      context,
      title: l10n.removeFromGroup,
      message: l10n.removeFromGroupConfirm(member.displayName),
      confirmLabel: l10n.remove,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref
          .read(roomRepositoryProvider)
          .kickRoomMember(roomId, member.userId);
      ref.invalidate(roomMembersProvider(roomId));
      ref.invalidate(roomInfoProvider(roomId));
      ref.invalidate(conversationInfoProvider(roomId));
      ref.read(conversationsProvider.notifier).triggerBackgroundSync();
      if (context.mounted) {
        AppToast.show(context, l10n.removedFromGroupToast(member.displayName));
      }
    } catch (e) {
      if (context.mounted)
        AppToast.show(context, l10n.removeFailed(friendlyErrorMessage(e)));
    }
  }

  // ─── Build popup items ───────────────────────────────────────────────

  List<PopupMenuEntry<String>> _items(AppLocalizations l10n) {
    const itemPadding = EdgeInsets.symmetric(horizontal: 14);
    const normalStyle = TextStyle(
      fontSize: 13,
      color: AppColors.textPrimary,
      fontWeight: FontWeight.w500,
    );
    const dangerStyle = TextStyle(
      fontSize: 13,
      color: AppColors.unreadRed,
      fontWeight: FontWeight.w500,
    );
    if (isMe) {
      return [
        PopupMenuItem(
          value: 'leave',
          height: 36,
          padding: itemPadding,
          child: Text(l10n.leaveRoom, style: dangerStyle),
        ),
      ];
    }
    return [
      if (member.isAdmin)
        PopupMenuItem(
          value: 'demote',
          height: 36,
          padding: itemPadding,
          child: Text(l10n.demoteAdmin, style: normalStyle),
        )
      else
        PopupMenuItem(
          value: 'promote',
          height: 36,
          padding: itemPadding,
          child: Text(l10n.promoteToAdmin, style: normalStyle),
        ),
      PopupMenuItem(
        value: 'kick',
        height: 36,
        padding: itemPadding,
        child: Text(l10n.removeFromGroup, style: dangerStyle),
      ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return PopupMenuButton<String>(
      tooltip: l10n.options,
      icon: const Icon(Icons.more_horiz, size: 20),
      iconSize: 20,
      splashRadius: 18,
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      elevation: 6,
      color: AppColors.paneBg,
      onSelected: (v) => _onSelected(context, ref, v),
      itemBuilder: (_) => _items(l10n),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Header "..." popup — Copy nhóm
// ═══════════════════════════════════════════════════════════════════════════

/// PopupMenu cạnh "..." trong header "Danh sách thành viên (N)". Hiện
/// chỉ có 1 action "Copy nhóm" — tạo nhóm mới với cùng thành viên.
class _HeaderMoreMenu extends StatelessWidget {
  const _HeaderMoreMenu({required this.roomId, required this.memberIds});

  final String roomId;

  /// memberIds (đã trừ caller) — pass vào /rooms/new?seedMemberIds=...
  /// để CreateRoomScreen pre-select.
  final List<String> memberIds;

  Future<void> _onSelected(BuildContext context, String value) async {
    if (value == 'copy') {
      final qs = memberIds.isEmpty
          ? ''
          : '?seedMemberIds=${memberIds.join(',')}';
      context.push('/rooms/new$qs');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PopupMenuButton<String>(
      tooltip: l10n.options,
      icon: const Icon(Icons.more_horiz, size: 18),
      iconSize: 18,
      splashRadius: 18,
      padding: EdgeInsets.zero,
      // Anchor popup ở phía dưới-trái icon (mặc định bên dưới-phải gây tràn).
      position: PopupMenuPosition.under,
      // Bo góc 10px nhẹ + shadow nhỏ cho style Zalo gọn.
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      elevation: 6,
      color: AppColors.paneBg,
      onSelected: (v) => _onSelected(context, v),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'copy',
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            l10n.copyGroup,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
