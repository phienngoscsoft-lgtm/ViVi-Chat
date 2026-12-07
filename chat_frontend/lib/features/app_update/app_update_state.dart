import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_version.dart';
import '../../data/app_update_repository.dart';
import '../../data/models/app_update.dart';

final appUpdateProvider = NotifierProvider<AppUpdateNotifier, AppUpdateState>(
  AppUpdateNotifier.new,
);

/// Trạng thái hiển thị của dải "có bản mới".
class AppUpdateState {
  /// Kết luận mới nhất của backend. `null` = chưa hỏi được, hoặc nền tảng này
  /// chưa công bố bản nào.
  final AppUpdateStatus? status;

  /// Người dùng đã tắt dải thông báo cho đúng bản này.
  final bool dismissed;

  const AppUpdateState({this.status, this.dismissed = false});

  /// Bản bắt buộc bỏ qua được lời "để sau": người dùng không thể tắt nó đi.
  bool get shouldShowBanner {
    final current = status;
    if (current == null || !current.updateAvailable) return false;
    return current.updateRequired || !dismissed;
  }

  AppUpdateState copyWith({AppUpdateStatus? status, bool? dismissed}) {
    return AppUpdateState(
      status: status ?? this.status,
      dismissed: dismissed ?? this.dismissed,
    );
  }
}

class AppUpdateNotifier extends Notifier<AppUpdateState> {
  /// Khoảng cách tối thiểu giữa hai lần hỏi backend. Bản phát hành ra vài tuần
  /// một lần nên hỏi dày hơn chỉ tốn request mà không đổi kết quả.
  static const Duration minCheckInterval = Duration(hours: 6);

  /// Khoá lưu versionCode mà người dùng đã bấm "Để sau". Không gắn theo tài khoản
  /// vì bản cài là của cái máy, không của người đăng nhập.
  static const String dismissedVersionPrefsKey = 'app_update_dismissed_version';

  DateTime? _lastCheckedAt;

  /// Chặn hai lượt kiểm tra chồng nhau khi app vừa khởi động vừa được resume.
  Future<void>? _inFlight;

  @override
  AppUpdateState build() => const AppUpdateState();

  /// Hỏi backend nếu đã đủ xa lần hỏi trước. [force] bỏ qua giãn cách — dùng cho
  /// nút "Kiểm tra cập nhật" người dùng bấm tay.
  Future<void> checkForUpdate({bool force = false}) {
    if (!force && !_isDueForCheck()) return Future.value();
    return _inFlight ??= _runCheck().whenComplete(() => _inFlight = null);
  }

  /// Tắt dải thông báo cho bản hiện tại. Bản mới hơn ra sẽ hiện lại vì khoá lưu
  /// là versionCode cụ thể, không phải một cờ "đừng làm phiền nữa".
  Future<void> dismissCurrent() async {
    final version = state.status?.latestVersionCode;
    if (version == null) return;
    state = state.copyWith(dismissed: true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(dismissedVersionPrefsKey, version);
    } catch (e) {
      // Không giữ được lựa chọn qua lần mở app sau là phiền, nhưng không đáng để
      // giữ nguyên dải thông báo trên màn hình.
      debugPrint('AppUpdate: không lưu được lựa chọn "để sau": $e');
    }
  }

  bool _isDueForCheck() {
    final last = _lastCheckedAt;
    if (last == null) return true;
    return DateTime.now().difference(last) >= minCheckInterval;
  }

  Future<void> _runCheck() async {
    final version = await readAppVersion();
    if (version == null) {
      // Không biết mình là bản nào thì mọi so sánh đều vô nghĩa — im lặng còn hơn
      // báo nhầm là đã cũ.
      debugPrint(
        'AppUpdate: bỏ kiểm tra vì không đọc được phiên bản đang chạy',
      );
      return;
    }

    try {
      final status = await ref
          .read(appUpdateRepositoryProvider)
          .fetchStatus(
            platform: currentAppPlatform(),
            currentVersionCode: version.versionCode,
          );
      _lastCheckedAt = DateTime.now();
      if (status == null) {
        state = const AppUpdateState();
        return;
      }
      state = AppUpdateState(
        status: status,
        dismissed: await _wasDismissed(status.latestVersionCode),
      );
    } catch (e) {
      // Mất mạng hoặc server cũ chưa có endpoint này — không có gì để báo với
      // người dùng, lần resume sau sẽ thử lại.
      debugPrint('AppUpdate: không kiểm tra được bản mới: $e');
    }
  }

  Future<bool> _wasDismissed(int latestVersionCode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(dismissedVersionPrefsKey) == latestVersionCode;
    } catch (_) {
      return false;
    }
  }
}
