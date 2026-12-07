import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final callProximityServiceProvider = Provider<CallProximityService>((ref) {
  return CallProximityService();
});

/// Tắt màn hình khi người dùng kề máy vào tai trong lúc đàm thoại, như mọi ứng
/// dụng gọi điện.
///
/// Không có nó, màn hình vẫn sáng và vẫn nhận cảm ứng khi áp tai → má chạm
/// trúng nút "Kết thúc" và cúp máy giữa chừng. Chỉ cần khi cuộc gọi thoại nghe
/// qua loa trong; bật loa ngoài hoặc bật camera thì người dùng nhìn màn hình
/// nên phải trả màn về bình thường.
///
/// Wrapper IO thuần quanh method channel `app.chat/proximity` (cài đặt native ở
/// `MainActivity.kt`) — `features/call` gọi [setActive], không đụng channel.
/// Android dùng `PROXIMITY_SCREEN_OFF_WAKE_LOCK`; nền tảng khác chưa cài đặt
/// nên no-op.
class CallProximityService {
  static const _logName = 'call_proximity';
  static const _channel = MethodChannel('app.chat/proximity');

  /// Trạng thái đã yêu cầu, để không gọi lại platform channel thừa.
  bool _active = false;

  bool get _isSupportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Bật/tắt khoá màn hình theo cảm biến tiệm cận. Idempotent; nuốt mọi lỗi
  /// platform (máy không có cảm biến, ROM chặn wake lock) — mất tính năng phụ
  /// này không được phép làm hỏng cuộc gọi.
  Future<void> setActive(bool value) async {
    if (!_isSupportedPlatform || value == _active) return;
    _active = value;
    try {
      await _channel.invokeMethod<void>('setActive', {'active': value});
    } catch (e) {
      developer.log(
        'không đặt được proximity lock($value): $e',
        name: _logName,
      );
    }
  }
}
