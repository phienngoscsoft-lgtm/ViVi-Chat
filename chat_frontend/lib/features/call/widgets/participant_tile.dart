import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart' show VideoTrackRenderer;

import '../../../data/models/avatar.dart';
import '../../../services/call_media_service.dart';
import '../../chat/widgets/avatar_with_presence.dart';
import '../../../core/call/call_interaction_constants.dart';
import '../call_state.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 017/021 — Ô hiển thị một người trong cuộc gọi (kể cả chính mình):
/// video khi camera bật, avatar chữ cái khi tắt; góc dưới có tên + icon mic gạch
/// khi tắt tiếng (FR-009). Feature 021 thêm: viền sáng khi đang nói (FR-013),
/// huy hiệu ✋ khi giơ tay (FR-010), và emoji reaction bay lên (FR-007).
class ParticipantTile extends StatelessWidget {
  final CallTileInfo participant;

  /// Người này đang giơ tay → hiện huy hiệu ✋.
  final bool handRaised;

  /// Các reaction đang bay trên ô này (đã lọc theo identity ở lớp trên).
  final List<FlyingReaction> reactions;

  /// Tên người xem muốn thấy (tên gợi nhớ họ tự đặt). Null → dùng tên LiveKit
  /// mang theo, vốn là tên hiển thị toàn cục của chính người đó.
  final String? displayNameOverride;

  const ParticipantTile({
    super.key,
    required this.participant,
    this.handRaised = false,
    this.reactions = const [],
    this.displayNameOverride,
  });

  /// Màu viền khi đang nói — xanh lá nổi bật trên nền tối của cuộc gọi.
  static const Color _speakingBorderColor = Color(0xFF37D67A);

  @override
  Widget build(BuildContext context) {
    final videoTrack = participant.videoTrack;
    final name = displayNameOverride ?? participant.name;
    final label = participant.isScreenShare
        ? (participant.isLocal
              ? AppLocalizations.of(context)!.yourScreen
              : AppLocalizations.of(context)!.screenOf(name))
        : (participant.isLocal ? AppLocalizations.of(context)!.you : name);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: participant.isSpeaking
            ? Border.all(color: _speakingBorderColor, width: 3)
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          color: const Color(0xFF1D3038),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Ô chia sẻ màn hình CỦA CHÍNH MÌNH: KHÔNG render lại luồng —
              // cửa sổ app đang nằm trên chính màn hình bị capture nên hiển thị
              // sẽ lồng vô hạn ("màn hình trong màn hình"). Người khác vẫn thấy
              // màn hình thật; mình chỉ cần một placeholder xác nhận đang chia sẻ.
              if (participant.isScreenShare && participant.isLocal)
                const Center(child: _LocalScreenSharePlaceholder())
              else if (participant.cameraOn && videoTrack != null)
                _maybeMirror(
                  mirror: participant.mirror,
                  child: VideoTrackRenderer(videoTrack),
                )
              else
                Center(child: _avatar()),
              if (handRaised)
                const Positioned(top: 8, right: 8, child: _HandBadge()),
              Positioned(
                left: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (participant.isScreenShare) ...[
                        const Icon(
                          Icons.screen_share,
                          size: 14,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                      ] else if (participant.micMuted) ...[
                        const Icon(
                          Icons.mic_off,
                          size: 14,
                          color: Colors.redAccent,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
              // Emoji reaction bay lên — mỗi cái tự chạy hiệu ứng theo id.
              for (final reaction in reactions)
                _FlyingReactionView(
                  key: ValueKey(reaction.id),
                  emoji: reaction.emoji,
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Avatar khi camera tắt: ảnh thật nếu có [avatarUrl] (mang theo từ metadata
  /// participant), ngược lại hình người xám dùng chung của màn hình cuộc gọi.
  Widget _avatar() {
    final url = participant.avatarUrl;
    return AvatarWithPresence(
      displayName: displayNameOverride ?? participant.name,
      seed: participant.identity,
      avatar: url != null ? Avatar.singleUrl(url) : null,
      size: 96,
      useGenericPersonFallback: true,
    );
  }

  /// Lật gương theo trục ngang cho self-view camera trước. No-op khi [mirror] = false.
  Widget _maybeMirror({required bool mirror, required Widget child}) {
    if (!mirror) return child;
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.diagonal3Values(-1.0, 1.0, 1.0),
      child: child,
    );
  }
}

/// Feature 023 — Placeholder cho ô chia sẻ màn hình CỦA CHÍNH MÌNH. Không render
/// luồng video để tránh lồng vô hạn (app nằm trên chính màn hình đang capture);
/// chỉ xác nhận trạng thái đang chia sẻ. Người khác vẫn xem màn hình thật.
class _LocalScreenSharePlaceholder extends StatelessWidget {
  const _LocalScreenSharePlaceholder();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.screen_share, size: 40, color: Colors.white70),
        SizedBox(height: 8),
        Text(
          AppLocalizations.of(context)!.youAreSharingThisScreen,
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
      ],
    );
  }
}

/// Huy hiệu ✋ ở góc ô khi người đó đang giơ tay (FR-010).
class _HandBadge extends StatelessWidget {
  const _HandBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: const BoxDecoration(
        color: Colors.black54,
        shape: BoxShape.circle,
      ),
      child: const Text('✋', style: TextStyle(fontSize: 16)),
    );
  }
}

/// Một emoji reaction bay lên rồi mờ dần trong [kReactionTtl]. Tự chạy hiệu ứng
/// bằng [TweenAnimationBuilder] (không cần state) — khi bị lớp trên gỡ khỏi
/// danh sách thì widget biến mất.
class _FlyingReactionView extends StatelessWidget {
  final String emoji;

  const _FlyingReactionView({super.key, required this.emoji});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: kReactionTtl,
        curve: Curves.easeOut,
        builder: (context, t, child) {
          // Trôi lên ~72px và mờ dần ở 30% cuối hành trình.
          final dy = -72.0 * t;
          final opacity = t < 0.7 ? 1.0 : (1 - (t - 0.7) / 0.3).clamp(0.0, 1.0);
          return Align(
            alignment: const Alignment(0, 0.6),
            child: Opacity(
              opacity: opacity,
              child: Transform.translate(offset: Offset(0, dy), child: child),
            ),
          );
        },
        child: Text(emoji, style: const TextStyle(fontSize: 40)),
      ),
    );
  }
}
