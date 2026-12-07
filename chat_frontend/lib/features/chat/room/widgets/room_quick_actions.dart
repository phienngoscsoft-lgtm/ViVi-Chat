import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../data/room_repository.dart';
import '../../state/conversations_notifier.dart';
import '../../../../data/models/conversation_info.dart';
import '../../info/conversation_info_state.dart';
import '../../info/widgets/mute_duration_sheet.dart';
import '../room_state.dart';
import 'room_manage_sheet.dart';
import '../../../../core/errors/user_facing_error.dart';

/// Feature 014 — Hàng 4 nút action tròn dưới header room info, theo Zalo:
/// Tắt thông báo / Ghim hội thoại / Thêm thành viên / Quản lý nhóm.
///
/// Mute/Pin reuse handler từ feature 013 (gọi `muteConversationFromInfo` /
/// `pinConversationFromInfo`). Add member và Quản lý nhóm là US2 stub →
/// hiển thị toast "tính năng đang phát triển".
class RoomQuickActions extends ConsumerStatefulWidget {
  const RoomQuickActions({super.key, required this.info});
  final ConversationInfo info;

  @override
  ConsumerState<RoomQuickActions> createState() => _RoomQuickActionsState();
}

class _RoomQuickActionsState extends ConsumerState<RoomQuickActions> {
  bool _busy = false;

  Future<void> _onMuteTap() async {
    if (_busy) return;
    final isMuted = widget.info.isMutedNow();
    final selection = await showMuteDurationSheet(context, isMuted: isMuted);
    if (selection == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await muteConversationFromInfo(
        ref,
        conversationId: widget.info.conversationId,
        durationMinutes: selection.durationMinutes,
      );
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        final msg = selection.durationMinutes == null
            ? l10n.unmuteSuccess
            : l10n.muteGroupSuccess;
        AppToast.show(context, msg);
      }
    } catch (e) {
      if (mounted) {
        AppToast.show(
          context,
          AppLocalizations.of(context)!.cannotUpdate(friendlyErrorMessage(e)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _onPinTap() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    final newPinned = !widget.info.isPinned;
    try {
      await pinConversationFromInfo(
        ref,
        conversationId: widget.info.conversationId,
        pinned: newPinned,
      );
      if (mounted) {
        AppToast.show(
          context,
          newPinned ? l10n.toastPinGroupEnabled : l10n.toastPinDisabled,
        );
      }
    } catch (e) {
      if (mounted)
        AppToast.show(context, l10n.cannotUpdate(friendlyErrorMessage(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Tap "Thêm thành viên" — mọi thành viên (037, FR-024). Server quyết người
  /// được chọn vào thẳng hay phải chờ trưởng/phó nhóm duyệt.
  void _onAddMemberTap() {
    context.push('/rooms/${widget.info.conversationId}/members/add');
  }

  /// Tap "Quản lý nhóm" (admin) → switch cột Info Panel sang RoomManageView.
  /// Member tap → fallback "Rời nhóm" trực tiếp (non-admin không có manage
  /// screen). Member trong app này luôn không phải owner — nên skip dialog
  /// transfer ownership.
  Future<void> _onManageTap() async {
    if (widget.info.amIAdmin) {
      ref.read(roomManageOpenProvider.notifier).state = true;
      return;
    }
    await _runLeave();
  }

  Future<void> _runLeave() async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showRoomConfirmDialog(
      context,
      title: l10n.leaveGroupConfirmTitle,
      message: l10n.leaveGroupConfirmMessage,
      confirmLabel: l10n.leaveGroupConfirmTitle,
    );
    if (!ok || !mounted) return;
    try {
      await ref
          .read(roomRepositoryProvider)
          .leaveRoom(widget.info.conversationId);
      ref.read(conversationsProvider.notifier).triggerBackgroundSync();
      if (mounted) {
        AppToast.show(context, l10n.leaveGroupSuccess);
        context.go('/conversations');
      }
    } catch (e) {
      if (mounted)
        AppToast.show(context, l10n.leaveGroupFailed(friendlyErrorMessage(e)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isMuted = widget.info.isMutedNow();
    final isPinned = widget.info.isPinned;
    final amIAdmin = widget.info.amIAdmin;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _ActionButton(
            icon: isMuted
                ? Icons.notifications_off
                : Icons.notifications_none_outlined,
            label: isMuted ? l10n.mutedStatus : l10n.muteNotifications,
            active: isMuted,
            onTap: _onMuteTap,
          ),
          _ActionButton(
            icon: isPinned ? Icons.push_pin : Icons.push_pin_outlined,
            label: isPinned ? l10n.statusPinned : l10n.pin,
            active: isPinned,
            onTap: _onPinTap,
          ),
          _ActionButton(
            icon: Icons.person_add_outlined,
            label: l10n.addMemberButton,
            onTap: _onAddMemberTap,
          ),
          // Admin: "Quản lý nhóm" → switch panel sang RoomManageView.
          // Member: "Rời nhóm" → confirm + leaveRoom (Zalo pattern).
          _ActionButton(
            icon: amIAdmin ? Icons.settings_outlined : Icons.logout,
            label: amIAdmin ? l10n.manageGroupButton : l10n.leaveGroupButton,
            danger: !amIAdmin,
            onTap: _onManageTap,
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  /// Khi true → foreground màu đỏ (cho action nguy hiểm vd "Rời nhóm").
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final fg = danger
        ? AppColors.unreadRed
        : (active ? AppColors.brandBlue : AppColors.textPrimary);
    final bg = active
        ? AppColors.brandBlue.withValues(alpha: 0.12)
        : AppColors.paneBg;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      borderRadius: BorderRadius.circular(40),
      child: SizedBox(
        width: 72,
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
                border: active
                    ? null
                    : Border.all(color: AppColors.divider, width: 1),
              ),
              child: Icon(icon, size: 22, color: fg),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: fg, height: 1.2),
            ),
          ],
        ),
      ),
    );
  }
}
