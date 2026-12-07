import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final callLockScreenServiceProvider = Provider<CallLockScreenService>((ref) {
  return CallLockScreenService();
});

/// Cho màn hình cuộc gọi hiện đè lên màn khoá của máy — CHỈ trong lúc có cuộc
/// gọi.
///
/// Vì sao không khai `showWhenLocked` tĩnh trong manifest: khi đó mọi lần màn
/// hình tắt rồi bật lại, app hiện đè lên màn khoá dù máy chưa mở khoá thật
/// (keyguard chỉ bị che, không bị gỡ). Người dùng tưởng đã vào app, mở trình
/// chọn tệp hệ thống / Cài đặt → activity mới không được phép hiện đè nên máy
/// bật màn khoá lên, trông như "bị đá về màn hình khoá" (tái hiện rõ trên Oppo
/// ColorOS).
///
/// Wrapper IO thuần quanh method channel `app.chat/lock_screen` (cài đặt native
/// ở `MainActivity.kt`). Nền tảng khác Android no-op.
class CallLockScreenService {
  static const _logName = 'call_lock_screen';
  static const _channel = MethodChannel('app.chat/lock_screen');

  bool get _isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Bật/tắt hiện đè màn khoá. Nuốt mọi lỗi platform — mất tính năng phụ này
  /// không được làm hỏng cuộc gọi.
  Future<void> setShowOverLockScreen(bool value) async {
    if (!_isSupportedPlatform) return;
    try {
      await _channel.invokeMethod<void>('setShowOverLockScreen', {
        'show': value,
      });
    } catch (e) {
      developer.log(
        'không đặt được showOverLockScreen($value): $e',
        name: _logName,
      );
    }
  }
}
