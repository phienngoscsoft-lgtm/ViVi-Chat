import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../data/room_repository.dart';
import '../../state/conversations_notifier.dart';
import '../../../../data/models/conversation_info.dart';
import '../../../../data/models/room_settings.dart';
import '../room_settings_provider.dart';
import '../room_state.dart';
import 'room_avatar_modal.dart';
import 'room_manage_sheet.dart';
import 'room_transfer_ownership_dialog.dart';
import '../../../../core/errors/user_facing_error.dart';

/// Feature 014 US2 — Screen "Quản lý nhóm" (admin only) render trong cột
/// Info Panel (cột 4 của chat_shell), KHÔNG phải route fullscreen.
/// Style theo Zalo: header back + title + 4 nhóm setting + button "Giải tán".
///
/// Feature 029 — Các ô bật/tắt đọc và ghi cấu hình thật qua
/// [roomSettingsProvider]: lưu bền, có hiệu lực ở server, đồng bộ realtime sang
/// mọi thiết bị. Feature 037 thêm công tắc "Chế độ phê duyệt thành viên mới" và
/// mục "Duyệt thành viên". Riêng "Cho phép dùng link tham gia nhóm" chưa làm nên
/// hiển thị vô hiệu kèm nhãn "Sắp có" — thà nói thẳng là chưa làm còn hơn để
/// người dùng tin vào một lời hứa hệ thống không giữ.
class RoomManageView extends ConsumerWidget {
  const RoomManageView({super.key, required this.info});
  final ConversationInfo info;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomId = info.conversationId;
    final settings = ref.watch(roomSettingsProvider(roomId));
    // Người vừa bị hạ khỏi vai trò quản trị viên trong lúc màn hình đang mở sẽ
    // thấy các ô chuyển sang chỉ-đọc ngay, thay vì gạt xong mới nhận 403.
    final canEdit = info.amIAdmin;

    Future<void> save(RoomSettings next) async {
      try {
        await ref.read(roomSettingsProvider(roomId).notifier).save(next);
      } catch (error) {
        if (context.mounted) {
          AppToast.show(context, describeRoomSettingsError(error));
        }
      }
    }

    return Container(
      color: AppColors.paneBg,
      child: Column(
        children: [
          _Header(
            onBack: () =>
                ref.read(roomManageOpenProvider.notifier).state = false,
            trailing: _HeaderMoreMenu(info: info),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: [
                _PermissionsSection(
                  settings: settings,
                  canEdit: canEdit,
                  onChanged: save,
                ),
                const _Divider(),
                _SwitchesSection(
                  roomId: roomId,
                  settings: settings,
                  canEdit: canEdit,
                  onChanged: save,
                ),
                const _Divider(),
                _ItemsSection(info: info),
                // Chỉ trưởng nhóm mới thấy — backend cũng chỉ nhận của trưởng
                // nhóm (403 NOT_ROOM_OWNER), UI chỉ là hàng rào thứ nhất.
                if (info.amIOwner) ...[
                  const _Divider(),
                  DissolveRoomButton(info: info),
                ],
                const SizedBox(height: 24),
              ],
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
  const _Header({required this.onBack, this.trailing});
  final VoidCallback onBack;

  /// Widget hiển thị bên phải tiêu đề (vd icon "..." popup actions).
  final Widget? trailing;

  static const double _height = 64;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: _height,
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
              AppLocalizations.of(context)!.manageGroup,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          // Trailing slot — pass icon "..." popup hoặc ghost spacer 48px cân
          // back button trái (để title luôn căn giữa thật).
          SizedBox(
            width: 48,
            child: Align(alignment: Alignment.centerRight, child: trailing),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Section 1 — Permissions (5 checkbox cho phép thành viên)
// ═══════════════════════════════════════════════════════════════════════════

class _PermissionsSection extends StatelessWidget {
  const _PermissionsSection({
    required this.settings,
    required this.canEdit,
    required this.onChanged,
  });

  final RoomSettings settings;
  final bool canEdit;
  final ValueChanged<RoomSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context)!.allowMembersTo,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          _PermissionRow(
            label: AppLocalizations.of(context)!.permChangeNameAvatar,
            checked: settings.allowMemberEditProfile,
            canEdit: canEdit,
            onToggle: (value) =>
                onChanged(settings.copyWith(allowMemberEditProfile: value)),
          ),
          _PermissionRow(
            label: l10n.permissionPinDesc,
            checked: settings.allowMemberPin,
            canEdit: canEdit,
            onToggle: (value) =>
                onChanged(settings.copyWith(allowMemberPin: value)),
          ),
          _PermissionRow(
            label: AppLocalizations.of(context)!.permCreateNoteAppointment,
            checked: settings.allowMemberCreateNote,
            canEdit: canEdit,
            onToggle: (value) =>
                onChanged(settings.copyWith(allowMemberCreateNote: value)),
          ),
          _PermissionRow(
            label: AppLocalizations.of(context)!.permCreatePoll,
            checked: settings.allowMemberCreatePoll,
            canEdit: canEdit,
            onToggle: (value) =>
                onChanged(settings.copyWith(allowMemberCreatePoll: value)),
          ),
          _PermissionRow(
            label: AppLocalizations.of(context)!.permSendMessages,
            checked: settings.allowMemberSendMessage,
            canEdit: canEdit,
            onToggle: (value) =>
                onChanged(settings.copyWith(allowMemberSendMessage: value)),
          ),
        ],
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.label,
    required this.checked,
    required this.canEdit,
    required this.onToggle,
  });

  final String label;
  final bool checked;
  final bool canEdit;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: canEdit ? () => onToggle(!checked) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 12, top: 2),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    color: canEdit
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ),
            ),
            _SquareCheckbox(checked: checked),
          ],
        ),
      ),
    );
  }
}

/// Checkbox vuông (style Zalo): nền xanh khi tick + dấu check trắng,
/// outline xám khi không tick.
class _SquareCheckbox extends StatelessWidget {
  const _SquareCheckbox({required this.checked});
  final bool checked;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: checked ? AppColors.brandBlue : Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: checked ? AppColors.brandBlue : AppColors.textSecondary,
          width: 1.5,
        ),
      ),
      child: checked
          ? const Icon(Icons.check, size: 14, color: Colors.white)
          : null,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Section 2 — Switches (4 toggle settings)
// ═══════════════════════════════════════════════════════════════════════════

class _SwitchesSection extends StatelessWidget {
  const _SwitchesSection({
    required this.roomId,
    required this.settings,
    required this.canEdit,
    required this.onChanged,
  });

  final String roomId;
  final RoomSettings settings;
  final bool canEdit;
  final ValueChanged<RoomSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          _SwitchRow(
            label: AppLocalizations.of(context)!.permRequireApproval,
            value: settings.requireMemberApproval,
            onChanged: canEdit
                ? (value) =>
                      onChanged(settings.copyWith(requireMemberApproval: value))
                : null,
          ),
          _JoinRequestsEntry(
            roomId: roomId,
            approvalRequired: settings.requireMemberApproval,
          ),
          const _ThinDivider(),
          _SwitchRow(
            label: AppLocalizations.of(context)!.permHighlightAdmins,
            value: settings.highlightAdminMessages,
            onChanged: canEdit
                ? (value) => onChanged(
                    settings.copyWith(highlightAdminMessages: value),
                  )
                : null,
          ),
          const _ThinDivider(),
          _SwitchRow(
            label: AppLocalizations.of(context)!.permNewMembersReadHistory,
            value: settings.allowNewMemberReadHistory,
            onChanged: canEdit
                ? (value) => onChanged(
                    settings.copyWith(allowNewMemberReadHistory: value),
                  )
                : null,
          ),
          const _ThinDivider(),
          _UnavailableRow(label: AppLocalizations.of(context)!.permJoinLink),
        ],
      ),
    );
  }
}

/// Feature 029 US5 (FR-025) — Mục chưa dùng được: KHÔNG mang trạng thái bật hay
/// tắt, không phản ứng khi chạm. Một công tắc gạt được nhưng không có hiệu lực
/// là kiểu hỏng nguy hiểm hơn cả việc thiếu tính năng.
class _UnavailableRow extends StatelessWidget {
  const _UnavailableRow({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.paneAltBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              AppLocalizations.of(context)!.comingSoonBadge,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Feature 037 — Lối vào danh sách duyệt, kèm số yêu cầu đang chờ.
///
/// Hiện khi cờ phê duyệt bật, HOẶC khi còn yêu cầu dù cờ đã tắt (FR-014): tắt
/// công tắc không tự duyệt ai, nên những yêu cầu còn lại vẫn phải xử lý được.
class _JoinRequestsEntry extends ConsumerWidget {
  const _JoinRequestsEntry({
    required this.roomId,
    required this.approvalRequired,
  });

  final String roomId;
  final bool approvalRequired;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pendingCount =
        ref.watch(roomJoinRequestsProvider(roomId)).valueOrNull?.length ?? 0;
    if (!approvalRequired && pendingCount == 0) {
      return const SizedBox.shrink();
    }
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () => ref.read(roomJoinRequestsOpenProvider.notifier).state = true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.reviewMembers,
                style: TextStyle(fontSize: 14, color: AppColors.brandBlue),
              ),
            ),
            if (pendingCount > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.unreadRed,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$pendingCount',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            const SizedBox(width: 4),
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

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;

  /// Null = chỉ đọc (người xem không phải quản trị viên).
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                        height: 1.4,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.help_outline,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Switch.adaptive(
              value: value,
              onChanged: onChanged,
              activeThumbColor: AppColors.brandBlue,
            ),
          ],
        ),
      ),
    );
  }
}

class _ThinDivider extends StatelessWidget {
  const _ThinDivider();

  @override
  Widget build(BuildContext context) {
    return const Divider(height: 1, color: AppColors.divider);
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Container(height: 8, color: AppColors.paneAltBg);
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Section 3 — Items (Chặn khỏi nhóm / Trưởng & phó nhóm)
// ═══════════════════════════════════════════════════════════════════════════

class _ItemsSection extends StatelessWidget {
  const _ItemsSection({required this.info});

  final ConversationInfo info;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          // Feature 015 US2 — Đổi ảnh nhóm: chỉ admin (FR-012). Backend cũng
          // verify quyền — UI hide chỉ là first-line UX.
          if (info.amIAdmin)
            _ItemRow(
              icon: Icons.photo_camera_outlined,
              label: AppLocalizations.of(context)!.changeGroupPhoto,
              onTap: () => RoomAvatarModal.show(
                context,
                roomId: info.conversationId,
                roomName: info.name ?? AppLocalizations.of(context)!.group,
              ),
            ),
          Consumer(
            builder: (context, ref, _) => _ItemRow(
              icon: Icons.group_remove_outlined,
              label: AppLocalizations.of(context)!.blockFromGroup,
              onTap: () =>
                  ref.read(roomBlockedOpenProvider.notifier).state = true,
            ),
          ),
          // Backend và thao tác bổ nhiệm đã có sẵn từ Feature 014; mục này chỉ
          // thiếu lối vào nên trước đây hiện toast "đang phát triển" dù chức
          // năng chạy được ở màn Danh sách thành viên.
          Consumer(
            builder: (context, ref, _) => _ItemRow(
              icon: Icons.key_outlined,
              label: AppLocalizations.of(context)!.ownerAndDeputies,
              onTap: () =>
                  ref.read(roomLeadersOpenProvider.notifier).state = true,
            ),
          ),
        ],
      ),
    );
  }
}

/// Mục chưa dùng được: hiện mờ kèm nhãn "Sắp có", không phản ứng khi chạm.
class _UnavailableItemRow extends StatelessWidget {
  const _UnavailableItemRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 22, color: AppColors.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.paneAltBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              AppLocalizations.of(context)!.comingSoonBadge,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 22, color: AppColors.textPrimary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Section 4 — Giải tán nhóm (chỉ trưởng nhóm)
// ═══════════════════════════════════════════════════════════════════════════

/// Nút giải tán nhóm, kiểu Zalo: nằm cuối màn "Quản lý nhóm", nền đỏ nhạt,
/// chiếm trọn bề ngang.
///
/// Chủ ý đặt ở đây thay vì giấu trong menu "..." của header: đây là thao tác
/// KHÔNG hoàn tác được, người dùng cần tìm thấy nó ở đúng một chỗ và nhìn ra
/// ngay mức độ nguy hiểm, thay vì vấp phải nó khi đang tìm thứ khác.
class DissolveRoomButton extends ConsumerWidget {
  const DissolveRoomButton({super.key, required this.info});

  final ConversationInfo info;

  Future<void> _confirmAndDissolve(BuildContext context, WidgetRef ref) async {
    final confirmed = await showRoomConfirmDialog(
      context,
      title: AppLocalizations.of(context)!.dissolveGroup,
      message: AppLocalizations.of(context)!.dissolveGroupConfirm,
      confirmLabel: AppLocalizations.of(context)!.dissolveGroup,
      cancelLabel: AppLocalizations.of(context)!.no,
    );
    if (!confirmed || !context.mounted) return;

    try {
      await ref.read(roomRepositoryProvider).dissolveRoom(info.conversationId);
    } catch (error) {
      if (context.mounted) {
        AppToast.show(context, describeRoomSettingsError(error));
      }
      return;
    }

    ref.read(conversationsProvider.notifier).triggerBackgroundSync();
    if (!context.mounted) return;
    AppToast.show(context, AppLocalizations.of(context)!.groupDissolvedToast);
    ref.read(roomManageOpenProvider.notifier).state = false;
    context.go('/conversations');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: SizedBox(
        width: double.infinity,
        child: TextButton(
          onPressed: () => _confirmAndDissolve(context, ref),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.danger,
            backgroundColor: AppColors.danger.withValues(alpha: 0.08),
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: Text(
            AppLocalizations.of(context)!.dissolveGroup,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Header "..." popup menu — "Rời nhóm"
// ═══════════════════════════════════════════════════════════════════════════

/// PopupMenu trên header "Quản lý nhóm" (icon "..." bên phải title). Style
/// đồng nhất với "Copy nhóm" trong RoomMembersListView: compact item 36px,
/// font 13, rounded 10px.
///
/// Chỉ còn một action "Rời nhóm":
/// • Owner → mở dialog chọn trưởng mới → transfer + leave chain.
/// • Non-owner admin → confirm + leave (backend auto-promote nếu admin cuối).
///
/// "Giải tán nhóm" đã dời xuống [DissolveRoomButton] ở cuối màn — một thao tác
/// không hoàn tác được thì không nên có hai lối vào.
class _HeaderMoreMenu extends ConsumerWidget {
  const _HeaderMoreMenu({required this.info});
  final ConversationInfo info;

  Future<void> _runLeave(BuildContext context, WidgetRef ref) async {
    if (info.amIOwner) {
      // 1. Owner → chọn trưởng mới
      final newOwnerId = await showRoomTransferOwnershipDialog(
        context,
        info: info,
      );
      if (newOwnerId == null || !context.mounted) return;
      // 2. Confirm transfer + leave
      final ok = await showRoomConfirmDialog(
        context,
        title: AppLocalizations.of(context)!.transferOwnershipAndLeave,
        message: AppLocalizations.of(context)!.transferAndLeaveConfirm,
        confirmLabel: AppLocalizations.of(context)!.leaveRoom,
      );
      if (!ok || !context.mounted) return;
      // 3. Transfer
      try {
        await ref
            .read(roomRepositoryProvider)
            .transferRoomOwnership(info.conversationId, newOwnerId);
      } catch (e) {
        if (context.mounted) {
          showErrorToast(
            context,
            e,
            action: AppLocalizations.of(context)!.transferFailed,
          );
        }
        return;
      }
      // 4. Leave (giờ không còn là owner)
      if (!context.mounted) return;
      await _doLeave(context, ref);
      return;
    }

    // Non-owner: confirm + leave thẳng
    final ok = await showRoomConfirmDialog(
      context,
      title: AppLocalizations.of(context)!.leaveRoom,
      message: AppLocalizations.of(context)!.leaveGroupConfirm,
      confirmLabel: AppLocalizations.of(context)!.leaveRoom,
    );
    if (!ok || !context.mounted) return;
    await _doLeave(context, ref);
  }

  Future<void> _doLeave(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(roomRepositoryProvider).leaveRoom(info.conversationId);
      ref.read(conversationsProvider.notifier).triggerBackgroundSync();
      if (!context.mounted) return;
      AppToast.show(context, AppLocalizations.of(context)!.leftRoomToast);
      ref.read(roomManageOpenProvider.notifier).state = false;
      context.go('/conversations');
    } catch (e) {
      if (context.mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.leaveGroupFailedAction,
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: AppLocalizations.of(context)!.options,
      icon: const Icon(Icons.more_horiz, size: 20),
      iconSize: 20,
      splashRadius: 18,
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      elevation: 6,
      color: AppColors.paneBg,
      onSelected: (_) => _runLeave(context, ref),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'leave',
          height: 36,
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            AppLocalizations.of(context)!.leaveRoom,
            style: TextStyle(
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
