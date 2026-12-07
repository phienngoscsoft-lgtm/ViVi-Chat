import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/focus_tracker.dart';
import '../data/api_client.dart';
import '../data/models/server_health.dart';
import '../data/server_health_repository.dart';
import 'centrifugo_service.dart';
import 'device_network_status.dart';

/// Chuyện gì đang hỏng.
enum ConnectionFault {
  /// Không hỏng gì.
  none,

  /// Thiết bị không có kết nối mạng nào (Wi-Fi và di động đều tắt/rớt).
  deviceOffline,

  /// Thiết bị có mạng nhưng mạng đó không dẫn được tới máy chủ (không phân giải
  /// được tên miền, không có đường đi).
  networkPathBroken,

  /// Máy chủ không phục vụ: từ chối kết nối hoặc trả lỗi nội bộ.
  serverUnavailable,

  /// Máy chủ trả lời nhưng tự báo có thành phần hỏng (cơ sở dữ liệu, realtime).
  serverDegraded,

  /// Máy chủ khoẻ nhưng kênh tin nhắn tức thời của máy này không nối được.
  realtimeUnavailable,

  /// Đường truyền tới máy chủ vẫn thông nhưng chậm hoặc chập chờn: mọi thứ
  /// *chạy được*, chỉ là trễ và hay đứt quãng.
  slowLink,

  /// Có trục trặc nhưng chưa đủ bằng chứng để quy trách nhiệm.
  undetermined,
}

/// Lỗi thuộc về phía nào — đây chính là câu người dùng cần biết.
enum ConnectionBlame { none, client, server, undetermined }

extension ConnectionFaultBlame on ConnectionFault {
  ConnectionBlame get blame => switch (this) {
    ConnectionFault.none => ConnectionBlame.none,
    ConnectionFault.deviceOffline => ConnectionBlame.client,
    ConnectionFault.networkPathBroken => ConnectionBlame.client,
    ConnectionFault.serverUnavailable => ConnectionBlame.server,
    ConnectionFault.serverDegraded => ConnectionBlame.server,
    // Máy chủ báo kênh realtime của nó vẫn tốt, nhưng máy này không nối được —
    // thường do tường lửa/proxy chặn cổng WebSocket. Không quy được cho ai.
    ConnectionFault.realtimeUnavailable => ConnectionBlame.undetermined,
    // Nghiêng hẳn về đường truyền (máy chủ trả lời được, và trả lời từ bộ nhớ
    // tạm nên gần như không tốn công) — nhưng vẫn không loại trừ được máy chủ
    // đang nghẽn, nên không quy dứt khoát. Nhãn hiển thị nói rõ chỗ nghiêng đó.
    ConnectionFault.slowLink => ConnectionBlame.undetermined,
    ConnectionFault.undetermined => ConnectionBlame.undetermined,
  };
}

/// Ảnh chụp tình trạng kết nối tại một thời điểm.
class ConnectionStatus {
  final ConnectionFault fault;

  /// Lần hỏi thăm máy chủ gần nhất, `null` khi chưa hỏi lần nào.
  final ServerHealthProbe? lastProbe;

  /// Trạng thái kênh tin nhắn tức thời của chính máy này.
  final CentrifugoState realtimeState;

  /// Thời điểm bắt đầu của sự cố hiện tại — để UI nói "mất kết nối 2 phút".
  final DateTime? faultSince;

  final DateTime? checkedAt;

  /// Đang có một lần kiểm tra chạy dở.
  final bool checking;

  const ConnectionStatus({
    this.fault = ConnectionFault.none,
    this.lastProbe,
    this.realtimeState = CentrifugoState.disconnected,
    this.faultSince,
    this.checkedAt,
    this.checking = false,
  });

  bool get isHealthy => fault == ConnectionFault.none;

  ConnectionBlame get blame => fault.blame;

  ConnectionStatus copyWith({
    ConnectionFault? fault,
    ServerHealthProbe? lastProbe,
    CentrifugoState? realtimeState,
    DateTime? faultSince,
    DateTime? checkedAt,
    bool? checking,
  }) {
    return ConnectionStatus(
      fault: fault ?? this.fault,
      lastProbe: lastProbe ?? this.lastProbe,
      realtimeState: realtimeState ?? this.realtimeState,
      faultSince: faultSince ?? this.faultSince,
      checkedAt: checkedAt ?? this.checkedAt,
      checking: checking ?? this.checking,
    );
  }
}

final connectionMonitorProvider =
    StateNotifierProvider.autoDispose<ConnectionMonitor, ConnectionStatus>((
      ref,
    ) {
      // autoDispose để không ghim `centrifugoServiceProvider` (vốn autoDispose)
      // sống mãi — vòng đời kết nối realtime phải tiếp tục do đăng nhập/đăng
      // xuất quyết định, không phải do lớp theo dõi này.
      final centrifugo = ref.watch(centrifugoServiceProvider);
      final monitor = ConnectionMonitor(
        healthRepository: ref.watch(serverHealthRepositoryProvider),
        realtimeStateStream: centrifugo.stateStream,
        initialRealtimeState: centrifugo.currentState,
        isAppInBackground: () {
          final lifecycle = ref.read(focusTrackerProvider);
          return lifecycle == AppLifecycleState.paused ||
              lifecycle == AppLifecycleState.detached;
        },
      );
      // Không gọi `ref.onDispose(monitor.dispose)`: StateNotifierProvider tự dọn
      // notifier, thêm nữa là dispose hai lần.
      return monitor;
    });

/// Phân biệt "máy chủ chết" với "mạng của bạn có vấn đề".
///
/// Một mình trạng thái WebSocket không trả lời được câu hỏi đó: nó đứt trong cả
/// hai trường hợp. Nên mỗi khi có dấu hiệu trục trặc, lớp này đi thu thập thêm
/// bằng chứng — thiết bị còn giao diện mạng nào không, và máy chủ có trả lời một
/// yêu cầu HTTP đơn giản không — rồi mới kết luận.
class ConnectionMonitor extends StateNotifier<ConnectionStatus> {
  /// Kênh realtime rớt rồi tự nối lại là chuyện thường; chỉ coi là sự cố khi nó
  /// không tự khỏi trong khoảng này.
  static const Duration realtimeGraceDelay = Duration(seconds: 3);

  /// Các dấu hiệu khác (mạng đổi, một lời gọi API hỏng) đáng tin hơn nên phản
  /// ứng nhanh hơn, nhưng vẫn gom cụm để không bắn nhiều lần kiểm tra liền nhau.
  static const Duration signalDebounce = Duration(seconds: 1);

  /// Nhịp kiểm tra lại trong lúc đang có sự cố, để banner tự biến mất khi mọi
  /// thứ hồi phục mà người dùng không phải làm gì.
  static const Duration retryInterval = Duration(seconds: 10);

  /// Trên ngưỡng này thì coi là đường truyền chậm. `/api/health` trả kết quả
  /// đã tính sẵn trong bộ nhớ tạm nên bình thường chỉ mất vài chục mili giây.
  static const Duration slowLatency = Duration(seconds: 2);

  /// Cửa sổ nhìn lại để phát hiện chập chờn.
  static const Duration flapWindow = Duration(seconds: 60);

  /// Số lần kênh realtime rớt trong [flapWindow] đủ để gọi là chập chờn. Rớt
  /// một hai lần là chuyện bình thường của mọi mạng.
  static const int flappingRealtimeDrops = 3;

  /// Kết luận mới phải lặp lại ở lần kiểm kế tiếp mới được đổi banner; đây là
  /// khoảng chờ giữa hai lần đó khi chưa có nhịp kiểm tra định kỳ nào chạy.
  static const Duration confirmationDelay = Duration(seconds: 4);

  /// Số mẫu giữ lại để nhận ra "lúc được lúc không".
  static const int _probeHistoryLimit = 6;

  final ServerHealthRepository _healthRepository;
  final DeviceNetworkStatus _deviceNetwork;
  final bool Function() _isAppInBackground;

  StreamSubscription<CentrifugoState>? _realtimeSub;
  StreamSubscription<void>? _deviceNetworkSub;
  Timer? _pendingCheck;
  Timer? _retryTimer;
  bool _checkInFlight = false;

  /// Máy chủ có trả lời hay không ở vài lần thử gần nhất — dùng để nhận ra
  /// "lúc được lúc không", dấu hiệu kinh điển của mạng chập chờn.
  final List<({bool responded, DateTime at})> _probeHistory = [];

  /// Các mốc kênh realtime rớt gần đây.
  final List<DateTime> _realtimeDrops = [];

  /// Kết luận đang chờ được xác nhận ở lần kiểm kế tiếp. Nhờ nó mà một lần đo
  /// xui xẻo không làm banner nhấp nháy.
  ConnectionFault? _unconfirmedFault;

  ConnectionMonitor({
    required ServerHealthRepository healthRepository,
    required Stream<CentrifugoState> realtimeStateStream,
    required bool Function() isAppInBackground,
    CentrifugoState initialRealtimeState = CentrifugoState.disconnected,
    DeviceNetworkStatus? deviceNetwork,
  }) : _healthRepository = healthRepository,
       _deviceNetwork = deviceNetwork ?? DeviceNetworkStatus(),
       _isAppInBackground = isAppInBackground,
       super(ConnectionStatus(realtimeState: initialRealtimeState)) {
    _realtimeSub = realtimeStateStream.listen(_onRealtimeState);
    _deviceNetworkSub = _deviceNetwork.changes.listen(
      (_) => _scheduleCheck(signalDebounce),
    );
    serverReachabilitySignal.addListener(_onApiEvidence);
  }

  /// Người dùng bấm "Kiểm tra lại" — chạy ngay, và kết luận hiện luôn: họ vừa
  /// chủ động hỏi nên phải nhận được câu trả lời thật, không bắt chờ xác nhận.
  Future<void> checkNow() => _runCheck(showImmediately: true);

  void _onRealtimeState(CentrifugoState realtimeState) {
    final wasConnected = state.realtimeState == CentrifugoState.connected;
    state = state.copyWith(realtimeState: realtimeState);
    if (realtimeState == CentrifugoState.connected) {
      // Kênh realtime sống lại là bằng chứng đủ mạnh cho "mọi thứ ổn": nó chỉ
      // nối được khi cả mạng lẫn máy chủ đều hoạt động. Trừ khi nó vừa rớt lên
      // rớt xuống — lúc đó "ổn" chỉ là ảnh chụp của một khoảnh khắc may mắn.
      if (_isRealtimeFlapping()) {
        _scheduleCheck(signalDebounce);
      } else {
        _clearFault();
      }
      return;
    }
    if (wasConnected) _rememberRealtimeDrop();
    if (realtimeState == CentrifugoState.connecting) return;
    _scheduleCheck(realtimeGraceDelay);
  }

  void _rememberRealtimeDrop() {
    _realtimeDrops.add(DateTime.now());
    final cutoff = DateTime.now().subtract(flapWindow);
    _realtimeDrops.removeWhere((at) => at.isBefore(cutoff));
  }

  bool _isRealtimeFlapping() {
    final cutoff = DateTime.now().subtract(flapWindow);
    _realtimeDrops.removeWhere((at) => at.isBefore(cutoff));
    return _realtimeDrops.length >= flappingRealtimeDrops;
  }

  /// Mọi lời gọi API đều là một phép thử máy chủ miễn phí — dùng lại kết quả đó
  /// thay vì chờ nhịp kiểm tra định kỳ (xem [serverReachabilitySignal]).
  void _onApiEvidence() {
    final evidence = serverReachabilitySignal.value;
    if (evidence == null) return;
    if (evidence.reachable) {
      // Máy chủ trả lời được thì mọi kết luận "chết/không tới được" đều sai.
      final blamedWrongly =
          state.fault == ConnectionFault.serverUnavailable ||
          state.fault == ConnectionFault.networkPathBroken ||
          state.fault == ConnectionFault.deviceOffline ||
          state.fault == ConnectionFault.undetermined;
      if (blamedWrongly) _scheduleCheck(Duration.zero);
      return;
    }
    _scheduleCheck(signalDebounce);
  }

  void _scheduleCheck(Duration delay) {
    if (_isAppInBackground()) return;
    if (_pendingCheck?.isActive ?? false) return;
    _pendingCheck = Timer(delay, _runCheck);
  }

  Future<void> _runCheck({bool showImmediately = false}) async {
    if (_checkInFlight) return;
    _checkInFlight = true;
    state = state.copyWith(checking: true);
    try {
      final diagnosed = await _diagnose();
      final confirmed = _confirmed(diagnosed, showImmediately: showImmediately);
      if (confirmed != null) _applyFault(confirmed);
    } finally {
      _checkInFlight = false;
      if (mounted) state = state.copyWith(checking: false);
    }
  }

  /// Cổng chống nhấp nháy: một kết luận khác với thứ đang hiển thị chỉ được
  /// dùng khi nó lặp lại ở lần kiểm kế tiếp. Trả `null` nghĩa là "chưa đổi gì,
  /// chờ xác nhận".
  ///
  /// Hai lối tắt có chủ ý: người dùng tự bấm kiểm tra, và trường hợp hệ điều
  /// hành báo không còn giao diện mạng nào — bằng chứng dứt khoát, chờ thêm chỉ
  /// làm chậm một câu trả lời vốn đã chắc chắn.
  ConnectionFault? _confirmed(
    ConnectionFault fault, {
    required bool showImmediately,
  }) {
    if (fault == state.fault) {
      _unconfirmedFault = null;
      return fault;
    }
    if (showImmediately || fault == ConnectionFault.deviceOffline) {
      _unconfirmedFault = null;
      return fault;
    }
    if (_unconfirmedFault == fault) {
      _unconfirmedFault = null;
      return fault;
    }
    _unconfirmedFault = fault;
    // Đang khoẻ thì không có nhịp kiểm định kỳ nào chạy — phải tự hẹn lần kiểm
    // thứ hai, nếu không kết luận này sẽ nằm chờ mãi mãi.
    _scheduleCheck(confirmationDelay);
    return null;
  }

  Future<ConnectionFault> _diagnose() async {
    if (!await _deviceNetwork.hasNetworkInterface()) {
      return ConnectionFault.deviceOffline;
    }

    final probe = await _healthRepository.probe();
    if (!mounted) return state.fault;
    state = state.copyWith(lastProbe: probe, checkedAt: DateTime.now());
    _rememberProbe(probe);

    return switch (probe.outcome) {
      // Máy chủ trả lời ⇒ mạng thông và máy chủ sống; chỉ còn xét nội dung.
      ServerProbeOutcome.responded => _faultFromHealthyResponse(probe),
      ServerProbeOutcome.refused => ConnectionFault.serverUnavailable,
      ServerProbeOutcome.unreachable => ConnectionFault.networkPathBroken,
      ServerProbeOutcome.timedOut => ConnectionFault.undetermined,
      ServerProbeOutcome.unknown => ConnectionFault.undetermined,
    };
  }

  ConnectionFault _faultFromHealthyResponse(ServerHealthProbe probe) {
    final status = probe.httpStatus ?? 0;
    if (status >= 500) return ConnectionFault.serverUnavailable;
    if (probe.hasDegradedComponent) return ConnectionFault.serverDegraded;
    // Xét mạng yếu TRƯỚC kênh realtime: khi đường truyền chậm/chập chờn thì
    // WebSocket đứt là *hệ quả*, không phải nguyên nhân. Đảo thứ tự này sẽ đổ
    // cho tường lửa trong khi người dùng chỉ đang ở chỗ sóng kém.
    if (_isLinkUnhealthy(probe)) return ConnectionFault.slowLink;
    if (state.realtimeState != CentrifugoState.connected) {
      // Đường truyền nhanh và ổn định, HTTP thông, nhưng riêng WebSocket của
      // máy này thì không — lúc đó proxy/tường lửa mới là nghi phạm hợp lý.
      return ConnectionFault.realtimeUnavailable;
    }
    return ConnectionFault.none;
  }

  /// Đường truyền tuy thông nhưng không dùng được tử tế: quá chậm, hoặc lúc
  /// được lúc không.
  bool _isLinkUnhealthy(ServerHealthProbe probe) {
    final latencyMs = probe.latencyMs;
    if (latencyMs != null && latencyMs >= slowLatency.inMilliseconds) {
      return true;
    }
    return _isProbeFlapping() || _isRealtimeFlapping();
  }

  void _rememberProbe(ServerHealthProbe probe) {
    _probeHistory.add((responded: probe.serverResponded, at: DateTime.now()));
    if (_probeHistory.length > _probeHistoryLimit) _probeHistory.removeAt(0);
  }

  /// Cần ÍT NHẤT HAI lần đảo chiều (được → hỏng → được) mới gọi là chập chờn.
  /// Một lần đảo chiều là chuyện bình thường: máy chủ vừa hỏng, hoặc vừa hồi
  /// phục — không được biến hai sự kiện đó thành "mạng yếu".
  bool _isProbeFlapping() {
    final cutoff = DateTime.now().subtract(flapWindow);
    _probeHistory.removeWhere((sample) => sample.at.isBefore(cutoff));
    var reversals = 0;
    for (var i = 1; i < _probeHistory.length; i++) {
      if (_probeHistory[i].responded != _probeHistory[i - 1].responded) {
        reversals++;
      }
    }
    return reversals >= 2;
  }

  void _applyFault(ConnectionFault fault) {
    if (!mounted) return;
    if (fault == ConnectionFault.none) {
      _clearFault();
      return;
    }
    _retryTimer ??= Timer.periodic(
      retryInterval,
      (_) => _scheduleCheck(Duration.zero),
    );
    state = ConnectionStatus(
      fault: fault,
      lastProbe: state.lastProbe,
      realtimeState: state.realtimeState,
      faultSince: state.faultSince ?? DateTime.now(),
      checkedAt: state.checkedAt,
      checking: state.checking,
    );
  }

  void _clearFault() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _unconfirmedFault = null;
    if (!mounted) return;
    state = ConnectionStatus(
      realtimeState: state.realtimeState,
      lastProbe: state.lastProbe,
      checkedAt: state.checkedAt,
    );
  }

  @override
  void dispose() {
    serverReachabilitySignal.removeListener(_onApiEvidence);
    _realtimeSub?.cancel();
    _deviceNetworkSub?.cancel();
    _pendingCheck?.cancel();
    _retryTimer?.cancel();
    super.dispose();
  }
}
