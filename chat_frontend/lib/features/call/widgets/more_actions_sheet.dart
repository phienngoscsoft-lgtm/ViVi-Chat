import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/call/call_ui_flags.dart';
import '../../../services/call_media_service.dart';
import '../call_controller.dart';
import '../call_state.dart';
import 'invite_to_call_sheet.dart';
import 'poll_sheet.dart';
import 'qa_sheet.dart';
import 'raised_hands_sheet.dart';
import 'reaction_bar.dart';
import '../../../l10n/app_localizations.dart';

/// Bảng "⋯ Thêm" — gom những thao tác không nằm trên thanh điều khiển chính để
/// thanh dưới giữ đúng 5 nút như Zalo: thêm người, đổi camera, đổi chế độ xem.
///
/// Cảm xúc / giơ tay / bình chọn / Hỏi–Đáp chỉ xuất hiện ở đây khi cờ tính năng
/// tương ứng trong `core/call/call_ui_flags.dart` được bật. Mặc định chúng TẮT
/// nên không hiện ở bất kỳ đâu trong giao diện.
Future<void> showMoreActionsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF1D3038),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _MoreActionsSheet(hostContext: context),
  );
}

class _MoreActionsSheet extends ConsumerWidget {
  /// Context của màn hình gọi (không phải của sheet) — dùng để mở sheet kế tiếp
  /// SAU khi bảng này đã đóng; context của sheet lúc đó không còn dùng được.
  final BuildContext hostContext;

  const _MoreActionsSheet({required this.hostContext});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(callControllerProvider);
    final controller = ref.read(callControllerProvider.notifier);
    final media = ref.read(callMediaServiceProvider);
    final localIdentity = media.localIdentity;
    final handRaised =
        localIdentity != null && state.isHandRaisedBy(localIdentity);
    final raisedCount = state.raisedHands.length;

    /// Đóng bảng rồi chạy [action] trên context màn gọi. Đóng trước để sheet kế
    /// tiếp không chồng lên bảng này.
    void closeThen(void Function(BuildContext) action) {
      Navigator.of(context).pop();
      if (hostContext.mounted) action(hostContext);
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 20,
          children: [
            // Đổi camera chỉ có nghĩa trên thiết bị 2 camera và khi đang bật.
            if (!kIsWeb && state.cameraEnabled)
              _MoreAction(
                key: const Key('more-switch-camera'),
                icon: Icons.cameraswitch,
                label: AppLocalizations.of(context)!.switchCamera,
                onTap: () => closeThen((_) => controller.switchCamera()),
              ),
            _MoreAction(
              key: const Key('more-invite'),
              icon: Icons.person_add_alt_1,
              label: AppLocalizations.of(context)!.addPeople,
              onTap: () => closeThen(showInviteToCallSheet),
            ),
            if (kEnableCallReactions)
              _MoreAction(
                key: const Key('more-reaction'),
                icon: Icons.emoji_emotions_outlined,
                label: AppLocalizations.of(context)!.reactionsLabel,
                onTap: () => closeThen(
                  (host) =>
                      showReactionBar(host, onPick: controller.sendReaction),
                ),
              ),
            if (kEnableCallRaiseHand)
              _MoreAction(
                key: const Key('more-raise-hand'),
                icon: Icons.back_hand_outlined,
                label: handRaised
                    ? AppLocalizations.of(context)!.lowerHand
                    : AppLocalizations.of(context)!.raiseHand,
                highlighted: handRaised,
                onTap: () => closeThen((_) => controller.toggleRaisedHand()),
              ),
            if (kEnableCallRaiseHand && raisedCount > 0)
              _MoreAction(
                key: const Key('more-raised-hands-list'),
                icon: Icons.pan_tool_alt_outlined,
                label: AppLocalizations.of(context)!.handsRaised,
                badgeCount: raisedCount,
                onTap: () => closeThen(showRaisedHandsSheet),
              ),
            if (kEnableCallPoll)
              _MoreAction(
                key: const Key('more-poll'),
                icon: Icons.bar_chart,
                label: AppLocalizations.of(context)!.poll,
                highlighted:
                    state.activePoll != null && !state.activePoll!.closed,
                onTap: () => closeThen(showPollSheet),
              ),
            if (kEnableCallQa)
              _MoreAction(
                key: const Key('more-qa'),
                icon: Icons.help_outline,
                label: AppLocalizations.of(context)!.qaTitle,
                badgeCount: state.questions.length,
                onTap: () => closeThen(showQaSheet),
              ),
            _MoreAction(
              key: const Key('more-view-mode'),
              icon: state.viewMode == CallViewMode.grid
                  ? Icons.person_outline
                  : Icons.grid_view_outlined,
              label: state.viewMode == CallViewMode.grid
                  ? AppLocalizations.of(context)!.speakerShort
                  : AppLocalizations.of(context)!.gridShort,
              onTap: () => closeThen((_) => controller.toggleViewMode()),
            ),
          ],
        ),
      ),
    );
  }
}

/// Một ô thao tác trong bảng: icon tròn + nhãn dưới, xếp 4 ô mỗi hàng.
class _MoreAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Nền sáng khi thao tác đang ở trạng thái bật (đang giơ tay, đang có poll).
  final bool highlighted;
  final int badgeCount;

  const _MoreAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final circle = Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: highlighted ? Colors.white : Colors.white24,
      ),
      child: Icon(icon, color: highlighted ? Colors.black87 : Colors.white),
    );
    return SizedBox(
      width: 80,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (badgeCount > 0)
              Badge.count(count: badgeCount, child: circle)
            else
              circle,
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
