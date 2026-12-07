import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/call/call_ui_flags.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../services/call_media_service.dart';
import '../call_controller.dart';
import '../call_state.dart';
import 'call_backdrop.dart';
import 'invite_to_call_sheet.dart';
import 'more_actions_sheet.dart';
import 'poll_sheet.dart';
import 'qa_sheet.dart';
import 'raised_hands_sheet.dart';
import 'reaction_bar.dart';
import 'screen_source_picker.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 023 — Chia sẻ màn hình chỉ khả dụng trên Web và desktop native
/// (Windows/macOS/Linux); ẩn trên iOS/Android — người dùng điện thoại chỉ xem
/// (FR-004). Người xem không thấy nút, nhưng vẫn nhận được luồng chia sẻ.
bool get _canShareScreen =>
    kIsWeb ||
    defaultTargetPlatform == TargetPlatform.windows ||
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.linux;

/// Feature 017/021 — Hàng nút điều khiển trong cuộc gọi: mute (FR-009), loa ngoài
/// (FR-011, chỉ mobile), camera (FR-010), kết thúc; Feature 021 thêm reaction,
/// giơ tay, danh sách giơ tay và chuyển chế độ xem.
///
/// Thanh giữ đúng 5 nút một hàng như Zalo: nút nào tắt cờ trong
/// `core/call/call_ui_flags.dart` thì chuyển vào bảng "⋯ Thêm" chứ không mất
/// chức năng. Vẫn dùng [Wrap] để an toàn khi bật lại nhiều cờ cùng lúc.
class CallControls extends ConsumerWidget {
  const CallControls({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(callControllerProvider);
    final controller = ref.read(callControllerProvider.notifier);
    final media = ref.read(callMediaServiceProvider);
    final inCall = state.phase == CallPhase.inCall;
    // Micro, loa, camera điều khiển track của CHÍNH MÌNH — đã sống từ lúc vào
    // phòng, mà người gọi join LiveKit ngay trong pha đổ chuông (xem
    // CallController.startCall). Vì vậy chúng phải bấm được TRƯỚC khi bên kia
    // nghe máy: tắt tiếng, đổi loa, hay tắt camera đang phát hình là việc người
    // dùng thường làm ngay trong lúc chờ. Các nút còn lại (cảm xúc, giơ tay,
    // bình chọn, Hỏi–Đáp, chia sẻ màn hình, thêm người) cần có người khác trong
    // cuộc gọi mới có nghĩa nên vẫn chờ [inCall].
    final canControlOwnMedia =
        state.isActive && state.phase != CallPhase.incomingRinging;

    final localIdentity = media.localIdentity;
    final handRaised =
        localIdentity != null && state.isHandRaisedBy(localIdentity);
    final raisedCount = state.raisedHands.length;

    // Giới hạn bề ngang để trên màn hình rộng (web/desktop) các nút không
    // bị giãn cách nhau quá xa.
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          _ControlButton(
            key: const Key('call-toggle-mic'),
            icon: state.micEnabled ? Icons.mic : Icons.mic_off,
            active: !state.micEnabled,
            enabled: canControlOwnMedia,
            tooltip: state.micEnabled
                ? AppLocalizations.of(context)!.mute
                : AppLocalizations.of(context)!.unmuteMic,
            onTap: controller.toggleMicrophone,
          ),
          if (!kIsWeb)
            _ControlButton(
              key: const Key('call-toggle-speaker'),
              icon: state.speakerOn ? Icons.volume_up : Icons.volume_down,
              active: state.speakerOn,
              enabled: canControlOwnMedia,
              tooltip: AppLocalizations.of(context)!.speakerphone,
              onTap: controller.toggleSpeakerphone,
            ),
          if (kEnableCallReactions)
            _ControlButton(
              key: const Key('call-reaction'),
              icon: Icons.emoji_emotions_outlined,
              active: false,
              enabled: inCall,
              tooltip: AppLocalizations.of(context)!.sendReaction,
              onTap: () =>
                  showReactionBar(context, onPick: controller.sendReaction),
            ),
          if (kEnableCallRaiseHand)
            _ControlButton(
              key: const Key('call-raise-hand'),
              icon: Icons.back_hand_outlined,
              active: handRaised,
              enabled: inCall,
              tooltip: handRaised
                  ? AppLocalizations.of(context)!.lowerHand
                  : AppLocalizations.of(context)!.raiseHand,
              onTap: controller.toggleRaisedHand,
            ),
          if (kEnableCallRaiseHand && raisedCount > 0)
            _ControlButton(
              key: const Key('call-raised-hands-list'),
              icon: Icons.pan_tool_alt_outlined,
              active: false,
              enabled: inCall,
              badgeCount: raisedCount,
              tooltip: AppLocalizations.of(context)!.raisedHandsList,
              onTap: () => showRaisedHandsSheet(context),
            ),
          if (kShowCallViewModeOnMainBar)
            _ControlButton(
              key: const Key('call-view-mode'),
              icon: state.viewMode == CallViewMode.grid
                  ? Icons.person_outline
                  : Icons.grid_view_outlined,
              active: false,
              enabled: inCall,
              tooltip: state.viewMode == CallViewMode.grid
                  ? AppLocalizations.of(context)!.speakerView
                  : AppLocalizations.of(context)!.gridView,
              onTap: controller.toggleViewMode,
            ),
          // Feature 023 — Chia sẻ màn hình: chỉ Web/desktop (FR-004).
          if (_canShareScreen)
            _ControlButton(
              key: const Key('call-screen-share'),
              icon: state.isSharingScreen
                  ? Icons.stop_screen_share
                  : Icons.screen_share,
              active: state.isSharingScreen,
              enabled: inCall,
              tooltip: state.isSharingScreen
                  ? AppLocalizations.of(context)!.stopSharing
                  : AppLocalizations.of(context)!.shareScreen,
              onTap: () => _handleScreenShareTap(context, controller),
            ),
          if (kShowCallInviteOnMainBar)
            _ControlButton(
              key: const Key('call-invite'),
              icon: Icons.person_add_alt_1,
              active: false,
              enabled: inCall,
              tooltip: AppLocalizations.of(context)!.addPeople,
              onTap: () => showInviteToCallSheet(context),
            ),
          // Feature 022 — Bình chọn: sheet tự gate host (tạo) vs participant
          // (bỏ phiếu/xem kết quả) nên nút hiển thị cho mọi người (FR-014).
          if (kEnableCallPoll)
            _ControlButton(
              key: const Key('call-poll'),
              icon: Icons.bar_chart,
              active: state.activePoll != null && !state.activePoll!.closed,
              enabled: inCall,
              tooltip: AppLocalizations.of(context)!.poll,
              onTap: () => showPollSheet(context),
            ),
          if (kEnableCallQa)
            _ControlButton(
              key: const Key('call-qa'),
              icon: Icons.help_outline,
              active: false,
              enabled: inCall,
              badgeCount: state.questions.length,
              tooltip: AppLocalizations.of(context)!.qaTitle,
              onTap: () => showQaSheet(context),
            ),
          _ControlButton(
            key: const Key('call-toggle-camera'),
            icon: state.cameraEnabled ? Icons.videocam : Icons.videocam_off,
            active: state.cameraEnabled,
            enabled: canControlOwnMedia,
            tooltip: state.cameraEnabled
                ? AppLocalizations.of(context)!.turnOffCamera
                : AppLocalizations.of(context)!.turnOnCamera,
            onTap: () async {
              try {
                await controller.toggleCamera();
              } on CallPermissionDeniedException {
                if (context.mounted) {
                  AppToast.show(
                    context,
                    AppLocalizations.of(context)!.cameraPermissionNeeded,
                  );
                }
              }
            },
          ),
          if (kShowCallSwitchCameraOnMainBar && state.cameraEnabled && !kIsWeb)
            _ControlButton(
              key: const Key('call-switch-camera'),
              icon: Icons.cameraswitch,
              active: false,
              enabled: canControlOwnMedia,
              tooltip: AppLocalizations.of(context)!.switchCamera,
              onTap: controller.switchCamera,
            ),
          // Cửa vào các thao tác đã rời khỏi thanh chính: thêm người, đổi
          // camera, đổi chế độ xem.
          _ControlButton(
            key: const Key('call-more'),
            icon: Icons.more_horiz,
            active: false,
            enabled: inCall,
            // Số người giơ tay chỉ có nghĩa khi tính năng đó đang bật.
            badgeCount: kEnableCallRaiseHand ? raisedCount : 0,
            tooltip: AppLocalizations.of(context)!.swipeActionMore,
            onTap: () => showMoreActionsSheet(context),
          ),
          FloatingActionButton(
            key: const Key('call-hangup'),
            heroTag: null,
            shape: const CircleBorder(),
            backgroundColor: CallBackdrop.endRed,
            onPressed: controller.hangUp,
            child: const Icon(Icons.call_end, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// Feature 023 — Luồng bấm nút chia sẻ màn hình: đang chia sẻ thì dừng; ngược
/// lại, nếu có người khác đang chia sẻ thì hỏi xác nhận thay thế (FR-010); trên
/// desktop mở picker chọn nguồn, Web để trình duyệt tự hỏi; lỗi (thường do
/// macOS chưa cấp quyền Ghi màn hình) → hướng dẫn cấp quyền (FR-009).
Future<void> _handleScreenShareTap(
  BuildContext context,
  CallController controller,
) async {
  if (controller.isSharingScreen) {
    await controller.stopShare();
    return;
  }

  final takeover = controller.someoneElseSharing;
  if (takeover) {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.replaceSharerTitle),
        content: Text(AppLocalizations.of(context)!.replaceSharerBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            key: const Key('screen-share-takeover-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(AppLocalizations.of(context)!.replace),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
  }

  // Desktop tự dựng picker chọn nguồn; Web để trình duyệt mở getDisplayMedia.
  String? sourceId;
  if (!kIsWeb) {
    if (!context.mounted) return;
    sourceId = await showScreenSourcePicker(context);
    if (sourceId == null) return; // người dùng huỷ
  }

  try {
    await controller.startShare(sourceId: sourceId, notifyTakeover: takeover);
  } catch (_) {
    if (context.mounted) _showScreenShareError(context);
  }
}

/// Hướng dẫn khi không bắt đầu được chia sẻ — trên macOS thường do chưa cấp
/// quyền Ghi màn hình (FR-009); không để thất bại im lặng.
void _showScreenShareError(BuildContext context) {
  final isMacOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
  final message = isMacOS
      ? AppLocalizations.of(context)!.screenShareFailedMac
      : AppLocalizations.of(context)!.screenShareFailed;
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(AppLocalizations.of(context)!.shareScreen),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context)!.sessionNotSavedDismiss),
        ),
      ],
    ),
  );
}

class _ControlButton extends StatelessWidget {
  final IconData icon;

  /// true = trạng thái "đang bật" (nền sáng) để user thấy ngay cờ hiện tại.
  final bool active;
  final bool enabled;
  final String tooltip;
  final VoidCallback onTap;

  /// >0 thì hiện huy hiệu số ở góc (ví dụ số người đang giơ tay).
  final int badgeCount;

  const _ControlButton({
    super.key,
    required this.icon,
    required this.active,
    required this.enabled,
    required this.tooltip,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final button = RawMaterialButton(
      onPressed: enabled ? onTap : null,
      shape: const CircleBorder(),
      constraints: const BoxConstraints.tightFor(width: 56, height: 56),
      fillColor: active ? Colors.white : Colors.white24,
      child: Icon(icon, color: active ? Colors.black87 : Colors.white),
    );
    return Tooltip(
      message: tooltip,
      child: badgeCount > 0
          ? Stack(
              clipBehavior: Clip.none,
              children: [
                button,
                Positioned(
                  right: 0,
                  top: 0,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 18,
                      minHeight: 18,
                    ),
                    child: Text(
                      '$badgeCount',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ),
                ),
              ],
            )
          : button,
    );
  }
}
