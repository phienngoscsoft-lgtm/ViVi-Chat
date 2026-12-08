// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:io' as io;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// No-op trên web — không có local notification tự vẽ khi app bị kill (không
/// tồn tại khái niệm "background isolate" kiểu FCM native), nên không cần tải
/// avatar riêng. Tồn tại để đồng bộ symbol với bản native: facade
/// `notification_service.dart` export nguyên trạng file này trên web, và
/// `push_notification_manager.dart` gọi hàm này không phân biệt nền tảng.
Future<io.File?> loadAvatarFileForNotification(String? avatarUrl) async => null;

/// Đưa cửa sổ/tab của app lên trước khi người dùng click thông báo.
/// `dart:html` không expose `Window.focus()` nên phải gọi thẳng qua JS interop.
@JS('window.focus')
external void _focusBrowserWindow();

final notificationServiceProvider = Provider<NotificationService>((ref) {
  final service = NotificationService();
  service.init(); // Gọi init không đồng bộ ngay khi provider được tạo
  return service;
});

class NotificationService {
  html.AudioElement? _audioElement;
  String? _blobUrl;

  /// Được gọi khi người dùng click vào thông báo của trình duyệt (tham số là
  /// chatId). `bindNotificationTapToChatNavigation` gán để mở đúng hội thoại.
  void Function(String chatId)? onNotificationTap;

  /// No-op trên web — notification channel là khái niệm riêng của Android.
  /// Tồn tại để [main] có thể gọi thống nhất trên mọi nền tảng.
  static Future<void> ensureAndroidNotificationChannel() async {}

  /// No-op trên web — chuông riêng của iOS nằm trong container app native.
  /// Tồn tại để [main] có thể gọi thống nhất trên mọi nền tảng.
  static Future<void> installIosMessageSound() async {}

  /// Trình duyệt chặn AudioElement.play() cho tới khi trang nhận được một
  /// user gesture. Cờ này đánh dấu audio đã được "mở khóa" trong lần tương
  /// tác đầu tiên để các lần phát thông báo sau (kể cả khi tab ở nền) chạy được.
  bool _audioUnlocked = false;

  /// Khởi tạo và yêu quyền gửi thông báo đẩy ngoài màn hình
  Future<void> init() async {
    try {
      if (html.Notification.permission == 'default') {
        await html.Notification.requestPermission();
      }
    } catch (e) {
      html.window.console.warn('Failed to request notification permission: $e');
    }
    // Khởi động nạp âm thanh trước
    await _preloadAudio();
    _registerAudioUnlock();
  }

  /// Đăng ký mở khóa audio ở lần tương tác đầu tiên (Autoplay Policy).
  /// Listener tự gỡ sau khi mở khóa xong để không chạy lặp lại.
  void _registerAudioUnlock() {
    late final html.EventListener handler;
    handler = (html.Event _) {
      _unlockAudio();
      html.document.removeEventListener('pointerdown', handler);
      html.document.removeEventListener('keydown', handler);
      html.document.removeEventListener('touchstart', handler);
    };
    html.document.addEventListener('pointerdown', handler);
    html.document.addEventListener('keydown', handler);
    html.document.addEventListener('touchstart', handler);
  }

  /// Phát rồi tạm dừng ở chế độ tắt tiếng ngay trong ngữ cảnh user gesture,
  /// để trình duyệt "chấp thuận" phần tử audio cho các lần phát sau.
  Future<void> _unlockAudio() async {
    if (_audioUnlocked || _audioElement == null) return;
    final element = _audioElement!;
    final previousMuted = element.muted;
    element.muted = true;
    try {
      await element.play();
      element.pause();
      element.currentTime = 0;
      _audioUnlocked = true;
    } catch (error) {
      html.window.console.warn('Failed to unlock notification audio: $error');
    } finally {
      element.muted = previousMuted;
    }
  }

  /// Yêu cầu quyền thông báo đẩy ngoài màn hình (thực hiện từ user gesture)
  Future<bool> requestPermission() async {
    try {
      if (html.Notification.permission == 'default') {
        final status = await html.Notification.requestPermission();
        return status == 'granted';
      }
      return html.Notification.permission == 'granted';
    } catch (e) {
      html.window.console.warn('Failed to request notification permission: $e');
      return false;
    }
  }

  /// Cập nhật Badge của ứng dụng trên Web (tiêu đề Tab)
  void updateAppBadge(int count) {
    try {
      final baseTitle = 'ViVi Chat';
      if (count > 0) {
        html.document.title = '($count) $baseTitle';
      } else {
        html.document.title = baseTitle;
      }
    } catch (e) {
      html.window.console.warn('Failed to update app badge: $e');
    }
  }

  /// Nạp sẵn âm thanh thông báo vào Blob URL để sẵn sàng phát
  Future<void> _preloadAudio() async {
    if (_audioElement != null) return;
    try {
      final bytes = await rootBundle.load(
        'assets/sounds/message_notification.wav',
      );
      final blob = html.Blob([bytes.buffer.asUint8List()], 'audio/wav');
      _blobUrl = html.Url.createObjectUrlFromBlob(blob);
      _audioElement = html.AudioElement(_blobUrl)..preload = 'auto';
    } catch (e) {
      html.window.console.warn('Failed to preload notification audio: $e');
    }
  }

  /// Phát âm thanh thông báo tin nhắn mới
  Future<void> playMessageSound() async {
    try {
      if (_audioElement == null) {
        await _preloadAudio();
      }
      if (_audioElement != null) {
        // Reset thời gian phát về 0
        _audioElement!.currentTime = 0;
        // Phát; nếu bị Autoplay Policy chặn (chưa mở khóa) sẽ ném lỗi và log bên dưới
        await _audioElement!.play();
      }
    } catch (e) {
      html.window.console.warn('Error playing message sound: $e');
    }
  }

  /// Hiển thị thông báo ngoài màn hình (Desktop/Local Notification)
  Future<void> showLocalNotification(
    String title,
    String body, {
    String? chatId,
    String? messageId,
    // Web gom thông báo theo tag của html.Notification (không theo id số như
    // native): cùng tag thì thông báo mới thay chỗ cái cũ.
    String? notificationTag,
    // Web không điều khiển được âm thanh của html.Notification (app tự phát
    // chuông riêng), nhận tham số chỉ để đồng bộ API với bản native.
    bool silent = false,
    // html.Notification không hỗ trợ icon theo từng lần gọi (đã cố định
    // '/favicon.png' bên dưới) — nhận tham số chỉ để đồng bộ API với bản
    // native, không dùng tới.
    String? avatarUrl,
    // Số trên thông báo là khái niệm của launcher Android — nhận tham số chỉ
    // để đồng bộ API với bản native, không dùng tới.
    int? unreadCount,
  }) async {
    try {
      if (html.Notification.permission == 'granted') {
        final notification = html.Notification(
          title,
          body: body,
          icon: '/favicon.png', // Sử dụng icon mặc định của app
          tag: notificationTag ?? chatId,
        );
        // Click vào thông báo của trình duyệt: đưa tab lên trước rồi mở đúng
        // hội thoại. Không đăng ký listener này thì click chỉ đóng thông báo.
        notification.onClick.listen((_) {
          _focusBrowserWindow();
          notification.close();
          if (chatId != null && chatId.isNotEmpty) {
            onNotificationTap?.call(chatId);
          }
        });
      }
    } catch (e) {
      html.window.console.warn('Error showing local notification: $e');
    }
  }

  Future<void> cancelNotification(String chatId) async {}
  Future<void> cancelNotificationForMessage(
    String chatId,
    String messageId,
  ) async {}
  Future<void> cancelAllNotifications() async {}

  /// No-op trên web (không có local notification tự vẽ khi killed). Đồng bộ API
  /// với bản native để [PushNotificationManager] gọi thống nhất.
  Future<String?> consumeLaunchPayload() async => null;
}
