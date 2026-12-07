import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Số tin chưa đọc trên icon app ở màn hình chính của điện thoại.
///
/// Là plugin riêng chứ không phải một `MethodChannel` khai trong `MainActivity`:
/// trên Android, push tới lúc app đã tắt được xử lý ở isolate nền của
/// `firebase_messaging`, nơi chỉ có plugin đã đăng ký qua
/// `GeneratedPluginRegistrant` — kênh gắn vào activity không tồn tại ở đó, mà
/// đó lại đúng là lúc người dùng nhìn icon app nhiều nhất.
///
/// Chỉ có bản Android và iOS. Desktop có cơ chế riêng (dock macOS, taskbar
/// Windows) — xem `NotificationService.updateAppBadge`.
class AppIconBadge {
  const AppIconBadge._();

  @visibleForTesting
  static const MethodChannel channel = MethodChannel('app.chat/app_icon_badge');

  /// Đặt số hiển thị trên icon app; `0` (hoặc số âm) là gỡ số đi.
  static Future<void> setCount(int count) {
    return channel.invokeMethod<void>('setCount', {
      'count': count < 0 ? 0 : count,
    });
  }
}
