import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../data/models/conversation_info.dart';
import '../../../../data/models/room.dart';
import '../../../../data/room_repository.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../services/auth_storage.dart';
import '../../info/conversation_info_state.dart';
import '../../state/conversations_notifier.dart';
import '../../state/user_presence_state.dart';
import '../../widgets/avatar_with_presence.dart';
import '../room_state.dart';
import 'room_deputies_dialog.dart';
import 'room_manage_sheet.dart';
import 'room_transfer_ownership_dialog.dart';
import '../../../../core/errors/user_facing_error.dart';

/// Subview "Trưởng & phó nhóm" — mở từ mục cùng tên trong màn Quản lý nhóm.
///
/// Trước đây mục đó chỉ hiện toast "đang phát triển", dù cả backend lẫn thao tác
/// bổ nhiệm đều đã chạy được từ màn Danh sách thành viên. Màn này là lối vào
/// đúng tên gọi: chỉ liệt kê những người đang giữ vai trò, và cho bổ nhiệm hoặc
/// gỡ ngay tại chỗ thay vì bắt người dùng lục từng thành viên.
///
/// Trưởng nhóm là một người duy nhất ({@code conversations.created_by}) và không
/// gỡ được ở đây — muốn đổi thì dùng "Chuyển quyền trưởng nhóm" trong luồng rời
/// nhóm, vì đó là thao tác một chiều cần xác nhận riêng.
class RoomLeadersView extends ConsumerWidget {
  const RoomLeadersView({super.key, required this.info});

  final ConversationInfo info;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomId = info.conversationId;
    final membersAsync = ref.watch(roomMembersProvider(roomId));

    return Container(
      color: AppColors.paneBg,
      child: Column(
        children: [
          _Header(
            onBack: () =>
                ref.read(roomLeadersOpenProvider.notifier).state = false,
          ),
          Expanded(
            child: membersAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _ErrorView(
                error: error,
                onRetry: () => ref.invalidate(roomMembersProvider(roomId)),
              ),
              data: (members) => _LeadersBody(
                roomId: roomId,
                info: info,
                members: members,
                ownerId: info.createdBy,
                amIAdmin: info.amIAdmin,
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
              AppLocalizations.of(context)!.ownerAndDeputies,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          // Giữ chỗ cân với nút back để tiêu đề căn giữa thật.
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

class _LeadersBody extends ConsumerWidget {
  const _LeadersBody({
    required this.roomId,
    required this.info,
    required this.members,
    required this.ownerId,
    required this.amIAdmin,
  });

  final String roomId;
  final ConversationInfo info;
  final List<RoomMember> members;
  final String? ownerId;
  final bool amIAdmin;

  /// Người dùng đổi được vai trò của [member]: người khác theo luật chung,
  /// cộng chính mình — phó nhóm tự thôi chức được (backend cho phép).
  bool _canChangeRoleOf(RoomMember member, String? myUserId) =>
      member.userId == myUserId || info.canManageMember(member);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myUserId = ref.watch(myUserIdProvider).valueOrNull;
    final owner = members
        .where((m) => ownerId != null && m.userId == ownerId)
        .firstOrNull;
    final deputies = members
        .where((m) => m.isAdmin && m.userId != ownerId)
        .toList();
    // Phó nhóm không đụng được phó nhóm khác, nên dialog điều chỉnh chỉ đưa ra
    // những người họ thực sự đổi được — tick bỏ một người bị chặn chỉ ra 403.
    final adjustable = members
        .where((m) => m.userId != ownerId && _canChangeRoleOf(m, myUserId))
        .toList();

    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      children: [
        if (owner != null) ...[
          _SectionLabel(AppLocalizations.of(context)!.groupOwner),
          _LeaderRow(member: owner, isOwner: true),
        ],
        const SizedBox(height: 8),
        _SectionLabel(
          AppLocalizations.of(context)!.deputiesCount(deputies.length),
        ),
        if (deputies.isEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text(
              AppLocalizations.of(context)!.noDeputies,
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          )
        else
          for (final deputy in deputies)
            _LeaderRow(
              member: deputy,
              isOwner: false,
              onDemote: _canChangeRoleOf(deputy, myUserId)
                  ? () => _changeRole(context, ref, deputy, 'member')
                  : null,
            ),
        if (amIAdmin) ...[
          const Divider(height: 24, color: AppColors.divider),
          _ActionButton(
            label: AppLocalizations.of(context)!.promoteToAdmin,
            enabled: adjustable.isNotEmpty,
            onTap: () => _adjustDeputies(context, ref, adjustable),
          ),
          // Chuyển quyền là việc RIÊNG của trưởng nhóm: phó nhóm không tự trao
          // quyền cao nhất cho ai được, kể cả cho chính mình.
          if (info.amIOwner)
            _ActionButton(
              label: AppLocalizations.of(context)!.transferOwnership,
              enabled: members.length > 1,
              onTap: () => _transferOwnership(context, ref),
            ),
        ],
      ],
    );
  }

  /// Mở dialog "Điều chỉnh phó nhóm" rồi áp phần CHÊNH LỆCH giữa tập cũ và tập
  /// mới: ai vừa được tick thì bổ nhiệm, ai vừa bị bỏ tick thì gỡ. Người không
  /// đổi trạng thái không bị gọi lại — tránh N lời gọi thừa và tránh N tin hệ
  /// thống rác nếu về sau backend sinh tin cho mỗi lần đổi vai trò.
  Future<void> _adjustDeputies(
    BuildContext context,
    WidgetRef ref,
    List<RoomMember> adjustable,
  ) async {
    final currentDeputyIds = adjustable
        .where((m) => m.isAdmin)
        .map((m) => m.userId)
        .toSet();
    final picked = await showRoomDeputiesDialog(
      context,
      candidates: adjustable,
      currentDeputyIds: currentDeputyIds,
    );
    if (picked == null || !context.mounted) return;

    final toPromote = adjustable.where(
      (m) => !m.isAdmin && picked.contains(m.userId),
    );
    final toDemote = adjustable.where(
      (m) => m.isAdmin && !picked.contains(m.userId),
    );
    for (final member in [...toPromote, ...toDemote]) {
      if (!context.mounted) return;
      await _changeRole(
        context,
        ref,
        member,
        picked.contains(member.userId) ? 'admin' : 'member',
      );
    }
  }

  /// Chuyển quyền trưởng nhóm cho người khác. Khác luồng rời nhóm ở chỗ người
  /// chuyển VẪN Ở LẠI nhóm — họ tụt xuống làm phó nhóm, đúng như Zalo.
  ///
  /// Đây là thao tác một chiều (trao xong không tự lấy lại được) nên có bước
  /// xác nhận riêng sau khi đã chọn người.
  Future<void> _transferOwnership(BuildContext context, WidgetRef ref) async {
    final newOwnerId = await showRoomTransferOwnershipDialog(
      context,
      info: info,
      description: AppLocalizations.of(context)!.transferOwnershipHint,
    );
    if (newOwnerId == null || !context.mounted) return;

    final newOwner = members.where((m) => m.userId == newOwnerId).firstOrNull;
    final ok = await showRoomConfirmDialog(
      context,
      title: AppLocalizations.of(context)!.transferOwnership,
      message: AppLocalizations.of(context)!.transferOwnershipConfirm(
        newOwner?.displayName ?? AppLocalizations.of(context)!.thisMember,
      ),
      confirmLabel: AppLocalizations.of(context)!.transferShort,
    );
    if (!ok || !context.mounted) return;

    try {
      await ref
          .read(roomRepositoryProvider)
          .transferRoomOwnership(roomId, newOwnerId);
      ref.invalidate(roomMembersProvider(roomId));
      ref.invalidate(roomInfoProvider(roomId));
      ref.invalidate(conversationInfoProvider(roomId));
      ref.read(conversationsProvider.notifier).triggerBackgroundSync();
      if (!context.mounted) return;
      AppToast.show(
        context,
        AppLocalizations.of(context)!.ownershipTransferred,
      );
    } catch (error) {
      if (context.mounted) {
        showErrorToast(
          context,
          error,
          action: AppLocalizations.of(context)!.transferFailed,
        );
      }
    }
  }

  /// Đổi vai trò rồi làm mới mọi nguồn đang giữ vai trò cũ — thiếu một chỗ là
  /// giao diện hiện hai trạng thái mâu thuẫn cho tới lần tải sau.
  Future<void> _changeRole(
    BuildContext context,
    WidgetRef ref,
    RoomMember member,
    String newRole,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      await ref
          .read(roomRepositoryProvider)
          .changeMemberRole(roomId, member.userId, newRole);
      ref.invalidate(roomMembersProvider(roomId));
      ref.invalidate(roomInfoProvider(roomId));
      ref.invalidate(conversationInfoProvider(roomId));
      ref.read(conversationsProvider.notifier).triggerBackgroundSync();
      if (!context.mounted) return;
      AppToast.show(
        context,
        newRole == 'admin'
            ? l10n.promotedToAdminToast(member.displayName)
            : l10n.demotedToMemberToast(member.displayName),
      );
    } catch (error) {
      if (context.mounted) {
        AppToast.show(
          context,
          l10n.changeRoleFailed(friendlyErrorMessage(error)),
        );
      }
    }
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _LeaderRow extends ConsumerWidget {
  const _LeaderRow({
    required this.member,
    required this.isOwner,
    this.onDemote,
  });

  final RoomMember member;
  final bool isOwner;

  /// Null với trưởng nhóm (không gỡ được ở màn này) và với người xem không phải
  /// quản trị viên.
  final VoidCallback? onDemote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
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
                  member.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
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
                        isOwner
                            ? AppLocalizations.of(context)!.groupOwner
                            : AppLocalizations.of(context)!.groupAdmin,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.brandBlue,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (onDemote != null)
            TextButton(
              onPressed: onDemote,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.unreadRed,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                AppLocalizations.of(context)!.removeShort,
                style: TextStyle(fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}

/// Nút hành động full-width nền xám theo mẫu Zalo.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: enabled ? onTap : null,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.paneAltBg,
            foregroundColor: AppColors.textPrimary,
            disabledBackgroundColor: AppColors.paneAltBg,
            disabledForegroundColor: AppColors.textSecondary,
            elevation: 0,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          child: Text(
            label,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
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
            )!.cannotLoadList(friendlyErrorMessage(error)),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onRetry,
            child: Text(AppLocalizations.of(context)!.retry),
          ),
        ],
      ),
    );
  }
}
