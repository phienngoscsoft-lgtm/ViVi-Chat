import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/avatar.dart';
import '../../services/call_media_service.dart';
import '../chat/widgets/avatar_with_presence.dart';
import 'call_controller.dart';
import '../../core/call/call_interaction_constants.dart';
import '../../core/call/call_ui_flags.dart';
import 'call_participant_names.dart';
import 'call_state.dart';
import 'widgets/call_backdrop.dart';
import 'widgets/call_controls.dart';
import 'widgets/call_room_label.dart';
import 'widgets/participant_tile.dart';
import '../../core/l10n/current_l10n.dart';
import '../../l10n/app_localizations.dart';

/// Feature 017 — Màn hình trong cuộc gọi. Audio: avatar + trạng thái (US1);
/// video: 1:1 toàn màn + PiP của mình, hoặc lưới nhóm vuốt trang / chế độ người
/// nói. Tự pop khi cuộc gọi về idle (backend/bên kia kết thúc).
///
/// Lớp điều khiển (header + thanh nút) tự ẩn sau [kCallChromeAutoHideDelay] khi
/// đang đàm thoại video, chạm màn hình để hiện lại — trả toàn bộ khung hình cho
/// video như Zalo.
class CallScreen extends ConsumerStatefulWidget {
  const CallScreen({super.key});

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen>
    with WidgetsBindingObserver {
  Timer? _ticker;

  /// Hẹn giờ ẩn lớp điều khiển. Null = không có lịch ẩn nào đang chờ.
  Timer? _chromeHideTimer;
  bool _chromeVisible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Cập nhật thời lượng hiển thị mỗi giây khi đang đàm thoại.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _chromeHideTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    // Quay lại foreground: khôi phục camera/mic track mà OS đã dừng khi ở nền
    // (nếu không, remote thấy khung đen/đơ và có thể mất tiếng).
    if (lifecycleState == AppLifecycleState.resumed) {
      ref.read(callControllerProvider.notifier).onAppResumed();
    }
  }

  /// Rời màn gọi khi cuộc gọi kết thúc. Pop `/call` nếu được, nhưng KHÔNG bao
  /// giờ để lộ màn splash `/` (loading tạm) — kịch bản cold-start từ nút "Nghe"
  /// có thể còn splash nằm ngay dưới `/call`; nếu pop lộ splash sẽ kẹt spinner
  /// vĩnh viễn. Trường hợp đó (hoặc `/call` là frame duy nhất) → điều hướng
  /// tường minh về danh sách hội thoại.
  void _leaveCallScreen() {
    final router = GoRouter.of(context);
    if (context.canPop()) {
      context.pop();
    }
    final path = router.state.uri.path;
    if (path == '/' || path == '/call') {
      router.go('/conversations');
    }
  }

  /// Đồng bộ hẹn giờ ẩn với ngữ cảnh hiện tại: chỉ tự ẩn khi đang đàm thoại ở
  /// bố cục video. Ngoài ngữ cảnh đó (đang đổ chuông, bố cục audio) lớp điều
  /// khiển luôn hiện — người dùng cần thấy nút cúp máy ngay.
  void _syncChromeAutoHide({required bool enabled}) {
    if (!enabled) {
      _chromeHideTimer?.cancel();
      _chromeHideTimer = null;
      return;
    }
    if (!_chromeVisible || _chromeHideTimer != null) return;
    _chromeHideTimer = Timer(kCallChromeAutoHideDelay, () {
      _chromeHideTimer = null;
      if (mounted) setState(() => _chromeVisible = false);
    });
  }

  void _revealChrome() {
    _chromeHideTimer?.cancel();
    _chromeHideTimer = null;
    setState(() => _chromeVisible = true);
  }

  void _hideChrome() {
    _chromeHideTimer?.cancel();
    _chromeHideTimer = null;
    setState(() => _chromeVisible = false);
  }

  /// Chạm vào vùng trống của khung hình: đang hiện thì ẩn, đang ẩn thì hiện.
  void _handleSurfaceTap() {
    if (_chromeVisible) {
      _hideChrome();
    } else {
      _revealChrome();
    }
  }

  /// Chạm vào một ô người tham gia. Khi lớp điều khiển đang ẩn, cú chạm đầu chỉ
  /// "đánh thức" giao diện (giống Zalo) — tránh vô tình đổi bố cục khi người
  /// dùng chỉ muốn xem lại nút bấm.
  void _handleTileTap(CallTileInfo tile) {
    if (!_chromeVisible) {
      _revealChrome();
      return;
    }
    ref.read(callControllerProvider.notifier).toggleSpotlight(tile.identity);
    _revealChrome();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(callControllerProvider);
    final media = ref.watch(callMediaServiceProvider);

    // Cuộc gọi không còn — rời màn hình (sau khi build xong để tránh setState lồng).
    ref.listen<CallState>(callControllerProvider, (prev, next) {
      if (next.phase == CallPhase.idle && mounted) {
        _leaveCallScreen();
      }
    });

    return Scaffold(
      backgroundColor: const Color(0xFF102027),
      body: SafeArea(
        // Rebuild khi participant/track thay đổi (mute, camera, vào/rời).
        child: StreamBuilder<void>(
          stream: media.roomChangedStream,
          builder: (context, _) {
            final participants = media.remoteParticipants();
            final shareTiles = media.screenShareTiles();
            final hasRemoteVideo = participants.any((p) => p.cameraOn);
            // Có luồng chia sẻ → luôn dùng bố cục video để hiện ô lớn, kể cả khi
            // không ai bật camera (FR-005).
            final showVideoLayout =
                hasRemoteVideo || state.cameraEnabled || shareTiles.isNotEmpty;
            final autoHideChrome =
                showVideoLayout && state.phase == CallPhase.inCall;
            _syncChromeAutoHide(enabled: autoHideChrome);
            final chromeVisible = !autoHideChrome || _chromeVisible;

            return Stack(
              children: [
                // Positioned.fill để layout phủ toàn màn hình — con không
                // positioned trong Stack chỉ rộng bằng nội dung và bị neo
                // góc trên-trái, làm avatar/tên lệch khỏi giữa.
                if (showVideoLayout)
                  Positioned.fill(
                    // opaque để cú chạm vào khoảng trống giữa các ô vẫn bật/tắt
                    // lớp điều khiển; ô người tham gia có gesture riêng nên
                    // thắng ở arena và không bị handler này nuốt.
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _handleSurfaceTap,
                      child: _VideoLayout(
                        participants: participants,
                        shareTiles: shareTiles,
                        media: media,
                        onTileTap: _handleTileTap,
                      ),
                    ),
                  )
                else
                  // Nền xanh Zalo chỉ cho cuộc gọi thoại — bố cục video giữ nền
                  // tối của Scaffold để khung hình không bị ám màu.
                  Positioned.fill(
                    child: CallBackdrop(
                      child: _AudioLayout(
                        state: state,
                        participants: participants,
                      ),
                    ),
                  ),
                _Chrome(
                  visible: chromeVisible,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 40),
                      child: const CallControls(),
                    ),
                  ),
                ),
                if (showVideoLayout)
                  _Chrome(
                    visible: chromeVisible,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: _VideoHeader(
                        title: state.peerName ?? currentL10n().callTitle,
                        roomName: state.roomLabel,
                        status: _statusLine(state),
                        participantCount: state.participantCount,
                        shareTile: shareTiles.isEmpty ? null : shareTiles.first,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  String _statusLine(CallState state) {
    return switch (state.phase) {
      CallPhase.outgoingRinging => currentL10n().callRinging,
      CallPhase.connecting => currentL10n().callConnecting,
      CallPhase.inCall when state.reconnecting =>
        currentL10n().callReconnecting,
      CallPhase.inCall => _formatDuration(state.connectedAt),
      CallPhase.ended => state.endReason ?? currentL10n().pollEnded,
      _ => '',
    };
  }

  String _formatDuration(DateTime? connectedAt) {
    if (connectedAt == null) return '0:00';
    final elapsed = DateTime.now().difference(connectedAt);
    final minutes = elapsed.inMinutes;
    final seconds = elapsed.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}

/// Lớp phủ điều khiển (header / thanh nút) mờ dần khi ẩn. [IgnorePointer] để khi
/// đã ẩn, cú chạm rơi xuống khung hình bên dưới thay vì trúng nút vô hình.
class _Chrome extends StatelessWidget {
  final bool visible;
  final Widget child;

  const _Chrome({required this.visible, required this.child});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: kCallChromeFadeDuration,
        child: child,
      ),
    );
  }
}

/// Header của bố cục video: tên cuộc gọi + tên nhóm (nếu gọi trong nhóm) +
/// trạng thái/thời lượng, số người tham gia khi đông, và chỉ báo ai đang chia
/// sẻ màn hình.
class _VideoHeader extends StatelessWidget {
  final String title;

  /// Tên nhóm chứa cuộc gọi; null khi là cuộc gọi riêng hoặc [title] đã là tên
  /// nhóm (xem [CallState.roomLabel]).
  final String? roomName;
  final String status;
  final int participantCount;
  final CallTileInfo? shareTile;

  const _VideoHeader({
    required this.title,
    required this.roomName,
    required this.status,
    required this.participantCount,
    this.shareTile,
  });

  @override
  Widget build(BuildContext context) {
    final share = shareTile;
    final room = roomName;
    return Padding(
      padding: const EdgeInsets.only(top: 8, left: 16, right: 16),
      child: Column(
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (room != null) CallRoomLabel(roomName: room),
          Text(
            status,
            key: const Key('call-status-line'),
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          // Chỉ có ý nghĩa khi đông hơn 1:1 — cuộc gọi đôi thì tên đã đủ.
          if (participantCount > 2)
            Text(
              currentL10n().peopleInCall(participantCount),
              key: const Key('call-participant-count'),
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
          if (share != null) _ScreenShareBanner(tile: share),
        ],
      ),
    );
  }
}

/// Feature 023 — Chỉ báo "đang chia sẻ màn hình" ở đầu màn hình gọi: người
/// trình bày thấy "Bạn đang chia sẻ" (FR-012), người khác thấy tên người đang
/// trình bày (US3-AC1).
class _ScreenShareBanner extends StatelessWidget {
  final CallTileInfo tile;

  const _ScreenShareBanner({required this.tile});

  @override
  Widget build(BuildContext context) {
    final label = tile.isLocal
        ? AppLocalizations.of(context)!.youAreSharingScreen
        : AppLocalizations.of(context)!.someoneSharingScreen(tile.name);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.screen_share, size: 14, color: Color(0xFF37D67A)),
          const SizedBox(width: 4),
          Text(
            label,
            key: const Key('call-screen-share-banner'),
            style: const TextStyle(color: Color(0xFF37D67A), fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// Bố cục audio (US1): avatar + tên + trạng thái; hiện chỉ báo khi người kia
/// tắt tiếng (FR-009).
class _AudioLayout extends ConsumerWidget {
  final CallState state;
  final List<CallTileInfo> participants;

  const _AudioLayout({required this.state, required this.participants});

  /// Avatar lớn giữa màn audio. Ưu tiên avatar của người kia lấy từ metadata
  /// participant (nhất quán mọi máy, kể cả khi mình là người gọi); khi chưa ai
  /// join (đang đổ chuông outgoing) thì fallback [CallState.peerAvatarUrl].
  Widget _peerAvatar() {
    const avatarSize = 112.0;
    final remote = participants.isNotEmpty ? participants.first : null;
    final avatarUrl = remote?.avatarUrl ?? state.peerAvatarUrl;
    final displayName = state.peerName ?? remote?.name ?? '';
    return CallAvatarHalo(
      avatarSize: avatarSize,
      child: AvatarWithPresence(
        displayName: displayName,
        seed: remote?.identity ?? state.peerName ?? 'call',
        avatar: avatarUrl != null ? Avatar.singleUrl(avatarUrl) : null,
        size: avatarSize,
        useGenericPersonFallback: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final mutedNames = participants
        .where((p) => p.micMuted)
        .map((p) => p.name)
        .toList(growable: false);
    final statusLine = context
        .findAncestorStateOfType<_CallScreenState>()!
        ._statusLine(state);
    final roomName = state.roomLabel;
    return Column(
      children: [
        const Spacer(flex: 2),
        _peerAvatar(),
        const SizedBox(height: 16),
        Text(
          state.peerName ?? currentL10n().callTitle,
          style: theme.textTheme.headlineSmall?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (roomName != null) CallRoomLabel(roomName: roomName),
        const SizedBox(height: 8),
        Text(
          statusLine,
          key: const Key('call-status-line'),
          style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70),
        ),
        if (state.phase == CallPhase.inCall && mutedNames.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.mic_off, size: 14, color: Colors.redAccent),
                const SizedBox(width: 4),
                Text(
                  participants.length == 1
                      ? currentL10n().mutedLabel
                      : currentL10n().namesMuted(mutedNames.join(', ')),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
        if (state.isRoom && state.participantCount > 1)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              currentL10n().peopleInCall(state.participantCount),
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.white54),
            ),
          ),
        const Spacer(flex: 3),
        const SizedBox(height: 96), // chừa chỗ cho CallControls ở Stack dưới
      ],
    );
  }
}

/// Bố cục video: 1:1 dùng ô lớn toàn màn + PiP của mình (kiểu Zalo); từ 3 ô trở
/// lên dùng lưới đều vuốt trang, hoặc chế độ người nói khi có spotlight/chia sẻ.
/// Feature 021 gắn thêm huy hiệu giơ tay và emoji reaction lên từng ô.
class _VideoLayout extends ConsumerWidget {
  final List<CallTileInfo> participants;

  /// Feature 023 — Ô luồng chia sẻ màn hình (0 hoặc 1). Khi có, nó là ô lớn của
  /// bố cục trình bày; camera mọi người xuống thumbnail (FR-005).
  final List<CallTileInfo> shareTiles;
  final CallMediaService media;

  /// Chạm vào một ô — dùng để spotlight người đó.
  final void Function(CallTileInfo) onTileTap;

  const _VideoLayout({
    required this.participants,
    required this.shareTiles,
    required this.media,
    required this.onTileTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Ô chia sẻ đứng trước để làm ô lớn ở bố cục trình bày (SC-006).
    final localTile = media.localTile();
    final tiles = <CallTileInfo>[...shareTiles, ...participants, ?localTile];
    final viewMode = ref.watch(
      callControllerProvider.select((s) => s.viewMode),
    );
    final spotlightIdentity = ref.watch(
      callControllerProvider.select((s) => s.spotlightIdentity),
    );
    // Ô lớn: luồng chia sẻ > người được chạm chọn > người đang nói.
    final bigIdentity = shareTiles.isNotEmpty
        ? shareTiles.first.identity
        : (spotlightIdentity ?? media.dominantSpeaker);
    final raisedHands = ref.watch(
      callControllerProvider.select((s) => s.raisedHands),
    );
    final flyingReactions = ref.watch(
      callControllerProvider.select((s) => s.flyingReactions),
    );
    final currentPage = ref.watch(
      callControllerProvider.select((s) => s.currentPage),
    );
    final raisedIdentities = raisedHands.map((h) => h.identity).toSet();

    // Tên trong cuộc gọi do LiveKit mang theo là tên toàn cục — đổi sang tên
    // gợi nhớ người xem tự đặt, tra theo identity (chính là userId).
    final participantNames = ref.watch(callParticipantNamesProvider);

    // Gắn trạng thái giơ tay + reaction đang bay của đúng ô vào tile.
    Widget plainTile(CallTileInfo info) => ParticipantTile(
      participant: info,
      displayNameOverride: info.isLocal
          ? null
          : callDisplayName(participantNames, info.identity, info.name),
      handRaised: raisedIdentities.contains(info.identity),
      reactions: flyingReactions
          .where((r) => r.targetIdentity == info.identity)
          .toList(growable: false),
    );

    // Bản có cử chỉ: chạm để spotlight. Chỉ dùng ở lưới / chế độ người nói —
    // bố cục 1:1 dùng bản trần để cú chạm rơi xuống lớp bật/tắt điều khiển.
    Widget tappableTile(CallTileInfo info) => MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => onTileTap(info),
        child: plainTile(info),
      ),
    );

    if (tiles.isEmpty) {
      return Center(
        child: Text(
          currentL10n().waitingForOthers,
          style: TextStyle(color: Colors.white70),
        ),
      );
    }
    if (tiles.length == 1) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: plainTile(tiles.first),
      );
    }

    // Cuộc gọi đôi ở chế độ lưới → người kia toàn màn, mình là ô PiP nổi. Có
    // chia sẻ màn hình thì bỏ qua (đã là bố cục trình bày 3 ô trở lên).
    if (tiles.length == 2 &&
        shareTiles.isEmpty &&
        viewMode == CallViewMode.grid &&
        localTile != null) {
      final remoteTile = tiles.firstWhere(
        (t) => t.identity != localTile.identity,
      );
      return _OneOnOneLayout(
        big: remoteTile,
        pip: localTile,
        tileFor: plainTile,
      );
    }

    if (viewMode == CallViewMode.speaker) {
      return _SpeakerLayout(
        tiles: tiles,
        dominantIdentity: bigIdentity,
        tileFor: tappableTile,
      );
    }
    return _GridLayout(
      tiles: tiles,
      currentPage: currentPage,
      tileFor: tappableTile,
      onPageChanged: (page) =>
          ref.read(callControllerProvider.notifier).setCallPage(page),
    );
  }
}

/// Cuộc gọi đôi kiểu Zalo: người kia chiếm toàn khung, mình là ô nhỏ nổi ở một
/// góc — kéo để đổi góc, chạm để hoán đổi ai được xem lớn.
class _OneOnOneLayout extends StatefulWidget {
  final CallTileInfo big;
  final CallTileInfo pip;
  final Widget Function(CallTileInfo) tileFor;

  const _OneOnOneLayout({
    required this.big,
    required this.pip,
    required this.tileFor,
  });

  @override
  State<_OneOnOneLayout> createState() => _OneOnOneLayoutState();
}

class _OneOnOneLayoutState extends State<_OneOnOneLayout> {
  /// Góc ô PiP đang bám. Mặc định trên-phải như Zalo.
  Alignment _corner = const Alignment(1, -1);

  /// Đang kéo → bỏ hoạt ảnh để ô bám sát ngón tay.
  bool _dragging = false;

  /// Người dùng đã đổi chỗ: ô nhỏ thành ô lớn.
  bool _swapped = false;

  /// Quy đổi quãng kéo (pixel) sang hệ [Alignment] (-1..1) theo phần khung mà
  /// tâm ô PiP còn di chuyển được.
  Alignment _shift(Alignment current, Offset delta, Size frame) {
    final freeWidth = math.max(1.0, frame.width - kCallPipWidth);
    final freeHeight = math.max(1.0, frame.height - kCallPipHeight);
    return Alignment(
      (current.x + delta.dx * 2 / freeWidth).clamp(-1.0, 1.0),
      (current.y + delta.dy * 2 / freeHeight).clamp(-1.0, 1.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bigTile = _swapped ? widget.pip : widget.big;
    final pipTile = _swapped ? widget.big : widget.pip;
    return LayoutBuilder(
      builder: (context, constraints) {
        final frame = constraints.biggest;
        return Stack(
          children: [
            Positioned.fill(child: widget.tileFor(bigTile)),
            AnimatedAlign(
              alignment: _corner,
              duration: _dragging
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              child: Padding(
                padding: const EdgeInsets.all(kCallPipMargin),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    key: const Key('call-self-pip'),
                    onTap: () => setState(() => _swapped = !_swapped),
                    onPanStart: (_) => setState(() => _dragging = true),
                    onPanUpdate: (details) => setState(() {
                      _corner = _shift(_corner, details.delta, frame);
                    }),
                    // Thả ra thì bám về góc gần nhất — ô lơ lửng giữa khung che
                    // mất mặt người đang nói.
                    onPanEnd: (_) => setState(() {
                      _dragging = false;
                      _corner = Alignment(
                        _corner.x.isNegative ? -1 : 1,
                        _corner.y.isNegative ? -1 : 1,
                      );
                    }),
                    child: SizedBox(
                      width: kCallPipWidth,
                      height: kCallPipHeight,
                      child: widget.tileFor(pipTile),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Lưới đều mọi người; quá [kTilesPerPage] ô thì vuốt ngang sang trang kế
/// (FR-017), có chấm chỉ báo trang thay cho nút mũi tên.
class _GridLayout extends StatefulWidget {
  final List<CallTileInfo> tiles;
  final int currentPage;
  final Widget Function(CallTileInfo) tileFor;
  final ValueChanged<int> onPageChanged;

  const _GridLayout({
    required this.tiles,
    required this.currentPage,
    required this.tileFor,
    required this.onPageChanged,
  });

  @override
  State<_GridLayout> createState() => _GridLayoutState();
}

class _GridLayoutState extends State<_GridLayout> {
  late final PageController _pageController = PageController(
    initialPage: widget.currentPage,
  );

  @override
  void didUpdateWidget(_GridLayout oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Trang bị đổi từ nơi khác (ví dụ controller reset về 0 khi đổi bố cục).
    final target = widget.currentPage;
    if (target != oldWidget.currentPage &&
        _pageController.hasClients &&
        _pageController.page?.round() != target) {
      _pageController.jumpToPage(target);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // ≤ ngưỡng: mọi người một trang, không có chỉ báo trang.
    if (widget.tiles.length <= kTilesPerPage) {
      return _grid(widget.tiles);
    }
    final pageCount = (widget.tiles.length / kTilesPerPage).ceil();
    final page = widget.currentPage.clamp(0, pageCount - 1);
    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            key: const Key('call-grid-pages'),
            controller: _pageController,
            itemCount: pageCount,
            onPageChanged: widget.onPageChanged,
            itemBuilder: (context, index) {
              final start = index * kTilesPerPage;
              final end = math.min(start + kTilesPerPage, widget.tiles.length);
              return _grid(widget.tiles.sublist(start, end));
            },
          ),
        ),
        _PageDots(page: page, pageCount: pageCount),
      ],
    );
  }

  Widget _grid(List<CallTileInfo> gridTiles) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isPortrait = constraints.maxHeight >= constraints.maxWidth;
        final columns = _gridColumns(gridTiles.length, isPortrait);
        final rows = (gridTiles.length / columns).ceil();
        const spacing = 8.0;
        const padding = 8.0;
        // Tính tỉ lệ ô để lưới lấp kín khung (không thừa khoảng trống).
        final cellWidth =
            (constraints.maxWidth - padding * 2 - spacing * (columns - 1)) /
            columns;
        final cellHeight =
            (constraints.maxHeight - padding * 2 - spacing * (rows - 1)) / rows;
        return GridView.count(
          crossAxisCount: columns,
          padding: const EdgeInsets.all(padding),
          mainAxisSpacing: spacing,
          crossAxisSpacing: spacing,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: cellWidth / cellHeight,
          children: [for (final tile in gridTiles) widget.tileFor(tile)],
        );
      },
    );
  }

  /// Số cột theo số ô + hướng: dọc ưu tiên xếp chồng (2 người → trên/dưới), ngang
  /// ưu tiên cạnh nhau. Trần 8 người → tối đa 3 cột.
  static int _gridColumns(int count, bool isPortrait) {
    if (count <= 1) return 1;
    if (count == 2) return isPortrait ? 1 : 2;
    if (count <= 4) return 2;
    return isPortrait ? 2 : 3;
  }
}

/// Chấm chỉ báo trang lưới — thay cặp nút ‹ › để cử chỉ vuốt là cách chuyển
/// trang duy nhất (giống Zalo).
class _PageDots extends StatelessWidget {
  final int page;
  final int pageCount;

  const _PageDots({required this.page, required this.pageCount});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var index = 0; index < pageCount; index++)
            Container(
              width: 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: index == page ? Colors.white : Colors.white38,
              ),
            ),
        ],
      ),
    );
  }
}

/// Chế độ người nói: 1 ô lớn (người được chạm chọn, người nói nổi trội, hoặc
/// luồng chia sẻ) + dải thumbnail những người còn lại (FR-014/015).
class _SpeakerLayout extends StatelessWidget {
  final List<CallTileInfo> tiles;
  final String? dominantIdentity;
  final Widget Function(CallTileInfo) tileFor;

  const _SpeakerLayout({
    required this.tiles,
    required this.dominantIdentity,
    required this.tileFor,
  });

  @override
  Widget build(BuildContext context) {
    final large = tiles.firstWhere(
      (t) => t.identity == dominantIdentity,
      orElse: () => tiles.first,
    );
    final others = tiles
        .where((t) => t.identity != large.identity)
        .toList(growable: false);
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: tileFor(large),
          ),
        ),
        SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            itemCount: others.length,
            separatorBuilder: (context, index) => const SizedBox(width: 8),
            itemBuilder: (context, index) =>
                AspectRatio(aspectRatio: 3 / 4, child: tileFor(others[index])),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
