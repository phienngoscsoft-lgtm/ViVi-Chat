import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/widgets/app_toast.dart';
import '../../../../data/models/conversation_info.dart';
import '../conversation_info_state.dart';
import 'mute_duration_sheet.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../core/errors/user_facing_error.dart';
import 'info_option_row.dart';

/// Hàng 3 action tròn dưới Header — Feature 013 FR-007.
/// Mute (open sheet) | Pin (toggle) | Tạo nhóm — feature 014 đã wire vào
/// route `/rooms/new` (pre-select peer hiện tại làm member đầu tiên).
class InfoQuickActions extends ConsumerStatefulWidget {
  const InfoQuickActions({
    super.key,
    required this.info,
    this.onCreateGroupComingSoon,
  });

  final ConversationInfo info;
  final VoidCallback? onCreateGroupComingSoon;

  @override
  ConsumerState<InfoQuickActions> createState() => _InfoQuickActionsState();
}

class _InfoQuickActionsState extends ConsumerState<InfoQuickActions> {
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
            ? l10n.toastMuteOff
            : l10n.toastMuteOn;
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
    setState(() => _busy = true);
    final newPinned = !widget.info.isPinned;
    try {
      await pinConversationFromInfo(
        ref,
        conversationId: widget.info.conversationId,
        pinned: newPinned,
      );
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        final msg = newPinned ? l10n.toastPinEnabled : l10n.toastPinDisabled;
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

  /// Ghim / tắt thông báo lưu trên hàng thành viên của conversation, nên DM
  /// chưa có tin nhắn nào (chưa có conversation) thì chưa lưu được — giải thích
  /// thay vì để request 403 rồi báo lỗi kỹ thuật.
  void _showNeedFirstMessage() {
    AppToast.show(context, AppLocalizations.of(context)!.needFirstMessage);
  }

  /// Feature 014 — Tap "Tạo nhóm": push route `/rooms/new` với seedPeerId là
  /// peer của DM hiện tại để pre-select họ làm thành viên đầu tiên.
  void _onCreateGroupTap() {
    final peerId = widget.info.peer?.id;
    final query = (peerId != null && peerId.isNotEmpty)
        ? '?seedPeerId=$peerId'
        : '';
    context.push('/rooms/new$query');
  }

  @override
  Widget build(BuildContext context) {
    final isMuted = widget.info.isMutedNow();
    final isPinned = widget.info.isPinned;
    final canSavePreferences = widget.info.hasRealConversation;

    final l10n = AppLocalizations.of(context)!;
    // Kiểu Viber: các tuỳ chọn là dòng có công tắc, không phải hàng nút tròn.
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InfoOptionRow(
            icon: isMuted
                ? Icons.notifications_off
                : Icons.notifications_none_outlined,
            label: l10n.muteNotification,
            toggleValue: isMuted,
            enabled: canSavePreferences,
            onTap: canSavePreferences ? _onMuteTap : _showNeedFirstMessage,
          ),
          InfoOptionRow(
            icon: isPinned ? Icons.push_pin : Icons.push_pin_outlined,
            label: l10n.pin,
            toggleValue: isPinned,
            enabled: canSavePreferences,
            onTap: canSavePreferences ? _onPinTap : _showNeedFirstMessage,
          ),
          InfoOptionRow(
            icon: Icons.group_add_outlined,
            label: l10n.createGroup,
            onTap: _onCreateGroupTap,
          ),
        ],
      ),
    );
  }
}
