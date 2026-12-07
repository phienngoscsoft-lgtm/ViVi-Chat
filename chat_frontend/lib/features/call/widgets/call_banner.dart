import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/api_client.dart';
import '../../../data/call_repository.dart';
import '../../../services/chat_channel.dart';
import '../active_call_status.dart';
import '../call_controller.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 017 — Banner "cuộc gọi đang diễn ra" trong màn hình chat (FR-013).
/// Hiện khi kênh hội thoại có cuộc gọi sống và mình chưa ở trong đó; bấm để
/// tham gia (FR-014). Ẩn khi nhận `call.status` ended.
///
/// Sự kiện ended có thể KHÔNG tới (mất kết nối, app ngủ ở nền, ngoài cửa sổ
/// recovery của Centrifugo) → banner sẽ treo lại dù cuộc gọi đã tàn. Vì vậy
/// banner tự đối chiếu với server: lúc hiện lên, mỗi [_recheckInterval] trong
/// lúc còn hiện, khi app quay lại foreground, và khi người dùng bấm Tham gia.
class CallBanner extends ConsumerStatefulWidget {
  /// Kênh hội thoại của màn chat đang mở (`chat:room:<id>` / `chat:dm:<dmKey>`).
  final String channel;

  const CallBanner({super.key, required this.channel});

  @override
  ConsumerState<CallBanner> createState() => _CallBannerState();
}

class _CallBannerState extends ConsumerState<CallBanner>
    with WidgetsBindingObserver {
  /// Nhịp đối chiếu lại với server khi banner đang hiện — đủ thưa để không tốn
  /// request, đủ dày để banner ma không nằm lại quá lâu trước mắt người dùng.
  static const Duration _recheckInterval = Duration(seconds: 30);

  /// Cuộc gọi đang được banner này theo dõi; đổi id thì phải xác minh lại.
  String? _watchedCallId;
  Timer? _recheckTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _recheckTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Lúc ngủ ở nền là lúc dễ mất sự kiện ended nhất → về foreground thì hỏi
    // lại server ngay thay vì chờ hết nhịp định kỳ.
    if (state == AppLifecycleState.resumed && _watchedCallId != null) {
      unawaited(_dropBannerIfCallEnded(_watchedCallId!));
    }
  }

  /// Bắt đầu theo dõi cuộc gọi đang hiện trên banner: xác minh ngay một lần rồi
  /// lặp lại theo [_recheckInterval]. No-op nếu đã theo dõi đúng cuộc gọi này.
  ///
  /// Gọi từ `build` — an toàn vì chỉ đặt timer và bắn request; mọi thay đổi
  /// provider đều nằm sau `await` nên rơi ra ngoài frame đang dựng.
  void _watchCall(String callId) {
    if (_watchedCallId == callId) return;
    _watchedCallId = callId;
    _recheckTimer?.cancel();
    _recheckTimer = Timer.periodic(
      _recheckInterval,
      (_) => unawaited(_dropBannerIfCallEnded(callId)),
    );
    unawaited(_dropBannerIfCallEnded(callId));
  }

  void _stopWatching() {
    _watchedCallId = null;
    _recheckTimer?.cancel();
    _recheckTimer = null;
  }

  /// Hỏi server cuộc gọi còn sống không; đã kết thúc (hoặc không còn tồn tại)
  /// → gỡ banner. Lỗi mạng/lỗi server KHÔNG gỡ: chỉ có bằng chứng "đã kết
  /// thúc" mới được phép làm banner biến mất.
  Future<void> _dropBannerIfCallEnded(String callId) async {
    try {
      final call = await ref.read(callRepositoryProvider).getById(callId);
      if (call != null && call.isLive) return;
    } on ApiException {
      return;
    } catch (_) {
      return;
    }
    if (!mounted) return;
    _clearBanner();
  }

  void _clearBanner() {
    _stopWatching();
    ref.read(activeCallStatusProvider.notifier).clearChannel(widget.channel);
  }

  Future<void> _joinCall({
    required String callId,
    required String mediaType,
  }) async {
    final controller = ref.read(callControllerProvider.notifier);
    try {
      final joined = await controller.joinOngoing(
        callId: callId,
        // Id nhóm thật để màn hình gọi tra được tên nhóm và tên gợi nhớ
        // của thành viên; null với kênh DM (không có id nhóm nào cả).
        conversationId: roomIdFromChannel(widget.channel),
        mediaType: mediaType,
        peerName: AppLocalizations.of(context)!.groupCall,
      );
      if (joined && mounted) GoRouter.of(context).push('/call');
    } on ApiException catch (e) {
      // 410 CALL_ENDED / 404 = banner đang hiện một cuộc gọi đã tàn: gỡ luôn
      // thay vì để người dùng bấm lại vào chỗ chết.
      if (e.status == 410 || e.status == 404) {
        if (!mounted) return;
        _clearBanner();
        AppToast.show(context, AppLocalizations.of(context)!.callEnded);
        return;
      }
      if (!mounted) return;
      AppToast.show(context, AppLocalizations.of(context)!.joinCallFailed);
    } catch (_) {
      if (!mounted) return;
      AppToast.show(context, AppLocalizations.of(context)!.joinCallFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(
      activeCallStatusProvider.select((map) => map[widget.channel]),
    );
    final callState = ref.watch(callControllerProvider);
    // Đang trong chính cuộc gọi này → không cần banner.
    if (status == null || callState.callId == status.callId) {
      if (_watchedCallId != null) _stopWatching();
      return const SizedBox.shrink();
    }
    _watchCall(status.callId);

    return Material(
      color: AppColors.brandBlue,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        key: const Key('call-banner-join'),
        onTap: () =>
            _joinCall(callId: status.callId, mediaType: status.mediaType),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(
                status.mediaType == 'video' ? Icons.videocam : Icons.call,
                size: 18,
                color: Colors.white,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppLocalizations.of(
                    context,
                  )!.callOngoingWithCount(status.participantCount),
                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                ),
              ),
              const Text(
                'Tham gia',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
