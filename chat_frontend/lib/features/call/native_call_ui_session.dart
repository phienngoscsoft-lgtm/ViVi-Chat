import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/router.dart';
import '../../core/widgets/app_toast.dart';
import '../../data/api_client.dart';
import '../../data/call_repository.dart';
import '../../data/models/call.dart';
import '../../l10n/app_localizations.dart';
import '../../services/call_push_service.dart';
import 'call_controller.dart';
import 'call_state.dart';

const String _logName = 'call_push';

/// Nối hành động Nghe / Từ chối trên UI cuộc gọi native vào luồng cuộc gọi của
/// app: Nghe → join qua luồng accept của 017 rồi mở màn hình gọi; cuộc gọi vừa
/// kết thúc (410) → toast.
///
/// [ref] phải sống chừng nào phiên còn nhận sự kiện: các hàm gọi lại bên dưới
/// đọc provider qua nó mỗi khi người dùng bấm.
Future<void> attachNativeCallUiSession(Ref ref) {
  return ref
      .read(callPushServiceProvider)
      .attachSession(
        // Cuộc gọi đang do UI trong app cầm (đổ chuông bằng lớp phủ / đang nghe
        // / đang đàm thoại) → sự kiện "decline" từ callkit chỉ là hệ quả của
        // việc app tự dọn UI native, không phải user bấm Từ chối.
        isHandledInApp: (callId) {
          final callState = ref.read(callControllerProvider);
          return callState.callId == callId && callState.isActive;
        },
        onDecline: (callId) => ref.read(callRepositoryProvider).decline(callId),
        onAccept: (callId) => _joinCallAcceptedOnNativeUi(ref, callId),
      );
}

Future<void> _joinCallAcceptedOnNativeUi(Ref ref, String callId) async {
  try {
    final joined = await ref
        .read(callControllerProvider.notifier)
        .acceptFromPush(callId);
    if (joined) {
      pushCallScreenOnce(ref.read(routerProvider));
    }
    return;
  } on ApiException catch (e) {
    developer.log(
      'acceptFromPush: ${e.code} (call đã kết thúc?)',
      name: _logName,
    );
    final context = rootNavigatorKey.currentContext;
    if (context != null && context.mounted) {
      AppToast.show(context, AppLocalizations.of(context)!.callEnded);
    }
  } catch (e) {
    developer.log('acceptFromPush lỗi: $e', name: _logName);
  }
  // Không vào được cuộc gọi. Nơi hệ thống giữ màn hình cuộc gọi, nó vẫn đang
  // hiện "đang đàm thoại" cho một cuộc không có tiếng — phải kết thúc hộ.
  final pushService = ref.read(callPushServiceProvider);
  if (pushService.systemOwnsCallUi) {
    await pushService.endAllNativeCalls();
  }
}

/// Phiên làm việc với màn hình cuộc gọi của hệ thống (CallKit trên iOS).
///
/// Phải được dựng ngay ở lần build ĐẦU TIÊN của app, không chờ đăng nhập xong
/// như phần còn lại của dịch vụ theo phiên: push VoIP đánh thức app ở nền, nơi
/// hệ điều hành không vẽ khung hình nào nữa sau khung đầu, nên mọi thứ chờ một
/// lần build lại (như `globalMessageListenerProvider`) sẽ không bao giờ chạy —
/// và người dùng bấm Nghe trên màn khoá mà không ai vào cuộc gọi.
///
/// Không làm gì trên nền tảng mà UI cuộc gọi native chỉ là màn đổ chuông
/// (Android): ở đó `global_chat_listener` nối phiên sau khi đăng nhập như cũ.
final systemCallUiSessionProvider = Provider<void>((ref) {
  final pushService = ref.watch(callPushServiceProvider);
  if (!pushService.systemOwnsCallUi) return;

  final session = _SystemCallUiSession(ref);
  pushService.attachSystemCallUi(session);
  unawaited(attachNativeCallUiSession(ref));
  ref.onDispose(session.dispose);
});

class _SystemCallUiSession implements SystemCallUiListener {
  /// Nhịp hỏi máy chủ xem cuộc gọi đang đổ chuông còn sống không.
  static const Duration _ringCheckInterval = Duration(seconds: 2);

  final Ref _ref;

  Timer? _ringWatchdog;
  bool _checkingRing = false;

  _SystemCallUiSession(this._ref);

  CallPushService get _pushService => _ref.read(callPushServiceProvider);

  @override
  void onRinging(String callId) {
    final callState = _ref.read(callControllerProvider);
    final answeredInApp =
        callState.callId == callId &&
        callState.isActive &&
        callState.phase != CallPhase.incomingRinging;
    if (answeredInApp) {
      // Người dùng đã bấm nghe trên lớp phủ trước khi push VoIP kịp tới: chuông
      // của hệ thống giờ là thừa.
      unawaited(_pushService.endNativeIncoming(callId));
      return;
    }
    _ref.read(callControllerProvider.notifier).yieldRingingToSystemUi(callId);
    _watchRinging(callId);
  }

  @override
  Future<void> onEnded(String callId) async {
    final callState = _ref.read(callControllerProvider);
    final inThisCall =
        callState.callId == callId &&
        callState.isActive &&
        callState.phase != CallPhase.incomingRinging;
    if (!inThisCall) return;
    await _ref.read(callControllerProvider.notifier).hangUp();
  }

  @override
  Future<void> onMuteChanged(String callId, {required bool muted}) async {
    if (_ref.read(callControllerProvider).callId != callId) return;
    await _ref
        .read(callControllerProvider.notifier)
        .setMicrophoneEnabled(!muted);
  }

  /// Tắt chuông khi cuộc gọi đã kết thúc mà lệnh hủy không tới được máy.
  ///
  /// Lệnh hủy chuông đi bằng push thường (không được đi kênh VoIP — iOS buộc
  /// mỗi push VoIP phải hiện một cuộc gọi) và bằng sự kiện realtime; cả hai đều
  /// có thể trễ hoặc mất khi app vừa bị đánh thức ở nền. Không có vòng hỏi này
  /// thì người gọi đã cúp mà iPhone vẫn reo tới hết giờ đổ chuông.
  void _watchRinging(String callId) {
    _ringWatchdog?.cancel();
    _ringWatchdog = Timer.periodic(
      _ringCheckInterval,
      (_) => unawaited(_stopRingingIfCallEnded(callId)),
    );
  }

  Future<void> _stopRingingIfCallEnded(String callId) async {
    if (_checkingRing) return;
    _checkingRing = true;
    try {
      if (!await _pushService.isRingingOnSystemUi(callId)) {
        _ringWatchdog?.cancel();
        return;
      }
      if (await _isCallOver(callId)) {
        _ringWatchdog?.cancel();
        await _pushService.endNativeIncoming(callId);
      }
    } finally {
      _checkingRing = false;
    }
  }

  /// Chỉ trả true khi máy chủ KHẲNG ĐỊNH cuộc gọi đã kết thúc. Không hỏi được
  /// (mất mạng, phiên hết hạn, khách mời không có quyền xem) → giữ chuông: nhỡ
  /// cuộc gọi thật tệ hơn chuông kêu dư. Cuộc gọi nhóm đã có người nghe vẫn là
  /// `active` trong lúc mình còn được mời, nên `active` không phải tín hiệu dừng.
  Future<bool> _isCallOver(String callId) async {
    final Call? call;
    try {
      call = await _ref.read(callRepositoryProvider).getById(callId);
    } catch (e) {
      developer.log('không xác minh được cuộc gọi $callId: $e', name: _logName);
      return false;
    }
    return call == null || !call.isLive;
  }

  void dispose() {
    _ringWatchdog?.cancel();
  }
}
