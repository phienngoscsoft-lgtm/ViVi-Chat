import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/user_presence.dart';
import '../../../data/presence_repository.dart';
import '../../../services/auth_storage.dart';

/// Feature 036 — Trạng thái hoạt động của những người đang hiển thị trên màn hình.
///
/// Trước đây mỗi máy tự suy trạng thái từ tín hiệu vào/ra kênh trò chuyện mà
/// riêng nó nhận được, nên điện thoại, máy tính và web cho ba kết quả khác
/// nhau. Giờ máy chủ là nguồn chân lý duy nhất và mọi máy đều hỏi cùng một chỗ.
class UserPresenceNotifier extends StateNotifier<Map<String, UserPresence>> {
  UserPresenceNotifier({
    required PresenceRepository repository,
    Duration refreshInterval = defaultRefreshInterval,
    bool listenToAppLifecycle = true,
  }) : _repository = repository,
       _refreshInterval = refreshInterval,
       super(const {}) {
    if (listenToAppLifecycle) {
      _lifecycleListener = AppLifecycleListener(
        onResume: _handleAppResumed,
        onHide: _handleAppHidden,
        onPause: _handleAppHidden,
      );
    }
  }

  /// Khớp chu kỳ quét của backend — hỏi dày hơn không cho dữ liệu mới hơn.
  static const Duration defaultRefreshInterval = Duration(seconds: 20);

  final PresenceRepository _repository;
  final Duration _refreshInterval;

  /// Đếm tham chiếu: cùng một người xuất hiện ở nhiều chỗ một lúc (dòng danh
  /// sách trò chuyện, tiêu đề khung chat, danh sách thành viên nhóm, bảng thông
  /// tin). Đếm để widget CUỐI CÙNG rời đi mới thật sự ngừng theo dõi.
  final Map<String, int> _watchCountByUserId = {};

  /// ĐÚNG MỘT timer cho cả ứng dụng. 50 avatar trên màn hình vẫn chỉ sinh ra
  /// một yêu cầu mạng mỗi chu kỳ, không phải 50.
  Timer? _timer;

  AppLifecycleListener? _lifecycleListener;
  bool _isFetching = false;

  /// Có yêu cầu hỏi-ngay đang chờ chạy ở cuối vòng lặp sự kiện hiện tại.
  bool _immediateFetchScheduled = false;

  /// Tập theo dõi đã đổi trong lúc một yêu cầu đang bay — phải hỏi lại ngay sau
  /// đó, nếu không người vừa xuất hiện phải chờ hết cả một chu kỳ mới đúng.
  bool _refetchAfterCurrent = false;

  /// Giờ máy chủ trừ giờ thiết bị tại lần hỏi gần nhất.
  ///
  /// Cần bù vì "Truy cập N phút trước" tính bằng hiệu hai mốc: mốc của máy chủ
  /// và giờ hiện tại của thiết bị. Đồng hồ thiết bị chạy nhanh 10 phút sẽ làm
  /// người ĐANG online hiện thành "Truy cập 10 phút trước".
  Duration _serverTimeOffset = Duration.zero;

  /// Giờ máy chủ ước lượng ở thời điểm hiện tại.
  DateTime get serverNow => DateTime.now().toUtc().add(_serverTimeOffset);

  /// Bắt đầu quan tâm tới trạng thái của [userId]. Gọi từ `initState`.
  void watch(String userId) {
    if (userId.isEmpty) return;
    final previousCount = _watchCountByUserId[userId] ?? 0;
    _watchCountByUserId[userId] = previousCount + 1;
    if (previousCount == 0) {
      // Người mới xuất hiện trên màn hình: hỏi ngay thay vì để họ hiện sai
      // suốt tới hết chu kỳ.
      _scheduleImmediateFetch();
    }
    _ensureTimerRunning();
  }

  /// Thôi quan tâm tới [userId]. Gọi từ `dispose`.
  void unwatch(String userId) {
    final previousCount = _watchCountByUserId[userId];
    if (previousCount == null) return;
    if (previousCount <= 1) {
      _watchCountByUserId.remove(userId);
    } else {
      _watchCountByUserId[userId] = previousCount - 1;
    }
    if (_watchCountByUserId.isEmpty) {
      _stopTimer();
    }
  }

  /// Gợi ý lạc quan từ tín hiệu vào kênh realtime: bật đang-hoạt-động ngay để
  /// giao diện có cảm giác nhanh. Lần hỏi kế tiếp của máy chủ luôn ghi đè.
  ///
  /// Cố tình KHÔNG có hàm đối xứng cho tín hiệu RỜI kênh: tín hiệu đó phát theo
  /// từng kết nối chứ không theo người dùng, nên đóng một thiết bị sẽ làm người
  /// còn đang dùng thiết bị khác bị báo nhầm là đã rời đi.
  void hintOnline(String userId) {
    if (!_watchCountByUserId.containsKey(userId)) return;
    final current = state[userId];
    if (current != null && current.online) return;
    state = {
      ...state,
      userId: UserPresence(online: true, lastActiveAt: serverNow),
    };
  }

  /// Cửa duy nhất để câu trả lời của máy chủ đi vào state.
  ///
  /// Tách thành một hàm có tên thay vì gán state ngay trong đường mạng: đường
  /// ghi state chỉ có một chỗ để đọc hiểu, và test dựng được tình huống mà
  /// không phải giả lập cả tầng mạng.
  @visibleForTesting
  void applyServerPresence(Map<String, UserPresence> presenceByUserId) {
    state = {...state, ...presenceByUserId};
  }

  void clearAll() {
    _watchCountByUserId.clear();
    _refetchAfterCurrent = false;
    _stopTimer();
    if (state.isNotEmpty) state = const {};
  }

  /// Gom một loạt [watch] liên tiếp thành MỘT lần hỏi.
  ///
  /// Danh sách trò chuyện đăng ký hàng chục người trong cùng một vòng lặp đồng
  /// bộ. Hỏi ngay tại mỗi lời gọi thì lần đầu chỉ có một id, còn những lời gọi
  /// sau bị bộ chặn trùng nuốt mất — người thứ hai trở đi phải chờ hết chu kỳ
  /// mới hiện đúng. Hoãn tới cuối vòng lặp thì tập id đã đầy đủ.
  void _scheduleImmediateFetch() {
    if (_immediateFetchScheduled) return;
    _immediateFetchScheduled = true;
    scheduleMicrotask(() {
      _immediateFetchScheduled = false;
      unawaited(_fetchNow());
    });
  }

  void _ensureTimerRunning() {
    if (_timer != null || _watchCountByUserId.isEmpty) return;
    _timer = Timer.periodic(_refreshInterval, (_) => unawaited(_fetchNow()));
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _handleAppHidden() {
    // Xuống nền thì không ai nhìn màn hình nữa — hỏi tiếp chỉ tốn pin và mạng.
    _stopTimer();
  }

  void _handleAppResumed() {
    if (_watchCountByUserId.isEmpty) return;
    unawaited(_fetchNow());
    _ensureTimerRunning();
  }

  Future<void> _fetchNow() async {
    if (_watchCountByUserId.isEmpty) return;
    if (_isFetching) {
      _refetchAfterCurrent = true;
      return;
    }
    _isFetching = true;
    try {
      final userIds = _watchCountByUserId.keys.toList(growable: false);
      final snapshot = await _repository.fetchPresence(userIds);
      if (!mounted) return;
      _serverTimeOffset = snapshot.serverTime.difference(
        DateTime.now().toUtc(),
      );
      state = {...state, ...snapshot.presenceByUserId};
    } catch (_) {
      // Giữ nguyên hiển thị gần nhất. Một lần mạng chập không được làm cả danh
      // sách nhảy sang "Không hoạt động" — sai kiểu đó còn tệ hơn chậm một nhịp.
    } finally {
      _isFetching = false;
      if (_refetchAfterCurrent) {
        _refetchAfterCurrent = false;
        _scheduleImmediateFetch();
      }
    }
  }

  @override
  void dispose() {
    _stopTimer();
    _lifecycleListener?.dispose();
    super.dispose();
  }
}

/// Đọc nhanh cờ online — giữ nguyên dạng `select()` ở nơi tiêu thụ để một thay
/// đổi trạng thái không kéo cả danh sách rebuild.
extension UserPresenceMapX on Map<String, UserPresence> {
  bool isOnline(String userId) => this[userId]?.online ?? false;

  UserPresence presenceOf(String userId) =>
      this[userId] ?? UserPresence.unknown;
}

final userPresenceProvider =
    StateNotifierProvider<UserPresenceNotifier, Map<String, UserPresence>>((
      ref,
    ) {
      // Dựng lại notifier khi đổi chủ phiên để trạng thái của tài khoản cũ
      // không mang sang tài khoản mới.
      ref.watch(currentAccountIdProvider);
      return UserPresenceNotifier(
        repository: ref.watch(presenceRepositoryProvider),
      );
    });
