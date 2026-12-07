import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../core/l10n/current_l10n.dart';

final callForegroundServiceProvider = Provider<CallForegroundService>((ref) {
  return CallForegroundService();
});

/// Giữ cuộc gọi sống khi màn hình tắt / app xuống nền:
/// - Wakelock (mọi nền tảng hỗ trợ): giữ màn hình sáng để OS không treo tiến
///   trình media khi user không tương tác.
/// - Foreground service (chỉ Android): thông báo thường trực + service loại
///   microphone/camera để hệ thống KHÔNG dừng mic/camera khi khoá màn hình.
///   iOS dựa vào `UIBackgroundModes = audio` trong Info.plist (không cần service).
///
/// Wrapper IO thuần — `features/call` gọi `start`/`stop`, không đụng thẳng plugin.
class CallForegroundService {
  static const _logName = 'call_fgs';
  static const _serviceId =
      1017; // cố định để start/stop khớp nhau (feature 017)

  bool _initialized = false;

  bool get _androidFgsSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Bật khi cuộc gọi vào trạng thái active. [video] quyết định thông báo Android.
  Future<void> start({required bool video}) async {
    await _enableWakelock();
    if (!_androidFgsSupported) return;
    try {
      _ensureInitialized();
      if (await FlutterForegroundTask.isRunningService) return;
      await FlutterForegroundTask.startService(
        serviceId: _serviceId,
        notificationTitle: currentL10n().callOngoingTitle,
        notificationText: video
            ? currentL10n().callOngoingVideo
            : currentL10n().callOngoingVoice,
      );
    } catch (e) {
      developer.log('không bật được foreground service: $e', name: _logName);
    }
  }

  /// Tắt khi cuộc gọi kết thúc / rời.
  Future<void> stop() async {
    await _disableWakelock();
    if (!_androidFgsSupported) return;
    try {
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
      }
    } catch (e) {
      developer.log('không tắt được foreground service: $e', name: _logName);
    }
  }

  void _ensureInitialized() {
    if (_initialized) return;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'call_foreground',
        channelName: currentL10n().callOngoingChannelName,
        channelDescription: currentL10n().callOngoingChannelDesc,
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
    _initialized = true;
  }

  Future<void> _enableWakelock() async {
    try {
      await WakelockPlus.enable();
    } catch (e) {
      developer.log('không bật được wakelock: $e', name: _logName);
    }
  }

  Future<void> _disableWakelock() async {
    try {
      await WakelockPlus.disable();
    } catch (e) {
      developer.log('không tắt được wakelock: $e', name: _logName);
    }
  }
}
