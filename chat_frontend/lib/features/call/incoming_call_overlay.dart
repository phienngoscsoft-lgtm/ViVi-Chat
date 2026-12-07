import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router.dart';
import '../../data/models/avatar.dart';
import '../chat/widgets/avatar_with_presence.dart';
import 'call_controller.dart';
import 'call_state.dart';
import 'widgets/call_backdrop.dart';
import 'widgets/call_room_label.dart';
import '../../l10n/app_localizations.dart';

/// Feature 017 — Host bọc toàn app (gắn trong `MaterialApp.builder`): khi có
/// lời mời cuộc gọi (`CallPhase.incomingRinging`) phủ màn hình đổ chuông lên
/// trên mọi màn hình hiện tại (FR-002). Đóng khi user nghe/từ chối hoặc nhận
/// `call.ring.stop` từ thiết bị khác (FR-021).
class CallOverlayHost extends ConsumerWidget {
  final Widget child;

  const CallOverlayHost({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final callState = ref.watch(callControllerProvider);
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        child,
        if (callState.phase == CallPhase.incomingRinging)
          _IncomingCallScreen(state: callState),
      ],
    );
  }
}

class _IncomingCallScreen extends ConsumerWidget {
  final CallState state;

  const _IncomingCallScreen({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(callControllerProvider.notifier);
    final theme = Theme.of(context);
    final roomName = state.roomLabel;
    return Material(
      // Nền xanh Zalo phủ kín: cùng tông với UI cuộc gọi đến native và màn hình
      // đang gọi, để cả luồng không nháy đổi màu qua từng màn.
      color: CallBackdrop.topColor,
      child: CallBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              const Spacer(flex: 2),
              _Avatar(name: state.peerName, avatarUrl: state.peerAvatarUrl),
              const SizedBox(height: 16),
              Text(
                state.peerName ?? AppLocalizations.of(context)!.incomingCall,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (roomName != null) CallRoomLabel(roomName: roomName),
              const SizedBox(height: 8),
              Text(
                switch ((state.isVideo, state.isRoom)) {
                  (true, true) => AppLocalizations.of(
                    context,
                  )!.incomingGroupVideoCall,
                  (true, false) => AppLocalizations.of(
                    context,
                  )!.incomingVideoCall,
                  (false, true) => AppLocalizations.of(
                    context,
                  )!.incomingGroupVoiceCall,
                  (false, false) => AppLocalizations.of(
                    context,
                  )!.incomingVoiceCall,
                },
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Colors.white70,
                ),
              ),
              const Spacer(flex: 3),
              Padding(
                padding: const EdgeInsets.only(bottom: 48),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _RoundAction(
                      key: const Key('call-decline'),
                      color: CallBackdrop.endRed,
                      icon: Icons.call_end,
                      label: AppLocalizations.of(context)!.decline,
                      onTap: controller.declineIncoming,
                    ),
                    _RoundAction(
                      key: const Key('call-accept'),
                      color: CallBackdrop.acceptGreen,
                      icon: state.isVideo ? Icons.videocam : Icons.call,
                      label: AppLocalizations.of(context)!.answer,
                      onTap: () async {
                        final router = ref.read(routerProvider);
                        try {
                          await controller.acceptIncoming();
                          pushCallScreenOnce(router);
                        } on CallPermissionDeniedException {
                          if (context.mounted) _showPermissionHelp(context);
                        } catch (_) {
                          // controller đã chuyển state ended kèm lý do
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPermissionHelp(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.micPermissionNeeded),
        content: Text(AppLocalizations.of(context)!.micPermissionForCall),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(AppLocalizations.of(context)!.close),
          ),
        ],
      ),
    );
  }
}

/// Ảnh người gọi trên màn đổ chuông. Dùng [AvatarWithPresence] để có cùng
/// cache ảnh + fallback chữ cái như phần còn lại của app: khi mạng chậm hoặc
/// URL hỏng thì hiện chữ cái đầu chứ không phải vòng tròn trống.
class _Avatar extends StatelessWidget {
  final String? name;
  final String? avatarUrl;

  const _Avatar({this.name, this.avatarUrl});

  @override
  Widget build(BuildContext context) {
    const size = 128.0;
    final url = avatarUrl;
    return CallAvatarHalo(
      avatarSize: size,
      child: AvatarWithPresence(
        displayName: name ?? '',
        seed: name ?? '',
        avatar: url == null ? null : Avatar.singleUrl(url),
        size: size,
        // Khớp UI cuộc gọi native trên mobile: chưa có avatar thì hiện hình
        // người xám, không phải chữ cái đầu.
        useGenericPersonFallback: true,
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _RoundAction({
    super.key,
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FloatingActionButton(
          heroTag: null,
          backgroundColor: color,
          onPressed: onTap,
          child: Icon(icon, color: Colors.white),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white70)),
      ],
    );
  }
}
