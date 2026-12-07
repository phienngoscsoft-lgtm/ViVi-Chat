import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../core/router.dart';
import 'notification_service.dart';

/// Mở màn hình hội thoại [chatId] sau cú tap vào thông báo hệ thống.
///
/// Chạy sau frame để chắc chắn router/navigator đã dựng xong; khi app mở lạnh
/// thì còn phải đợi splash vào màn chính, nếu không `go('/conversations')` của
/// splash ghi đè (xem [pushAfterSplashSettles]).
void openChatFromNotification(GoRouter Function() readRouter, String chatId) {
  if (chatId.isEmpty) return;
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      await pushAfterSplashSettles(readRouter(), '/chat/$chatId');
    } catch (e) {
      debugPrint('Không mở được hội thoại từ thông báo ($chatId): $e');
    }
  });
  // addPostFrameCallback KHÔNG tự yêu cầu một frame: khi cửa sổ đang ở nền,
  // app không vẽ gì nên callback nằm im mãi và cú tap không dẫn đi đâu. Phải
  // chủ động đánh thức vòng vẽ.
  WidgetsBinding.instance.ensureVisualUpdate();
}

/// Nối cú tap vào thông báo hệ thống với điều hướng vào đúng hội thoại, cho
/// các nền tảng KHÔNG đi qua push (desktop và web).
///
/// Trên Android/iOS việc này do `PushNotificationManager` lo — nhưng nó thoát
/// sớm ở nền tảng không phải mobile (cần Firebase), nên nếu không gắn ở đây
/// thì trên PC tap thông báo chỉ đưa cửa sổ lên mà vẫn đứng ở màn hình đang
/// mở. Gọi lại nhiều lần vô hại: chỉ gán lại handler.
Future<void> bindNotificationTapToChatNavigation({
  required NotificationService notificationService,
  required GoRouter Function() readRouter,
}) async {
  notificationService.onNotificationTap = (chatId) =>
      openChatFromNotification(readRouter, chatId);

  // App bị tắt hẳn, người dùng tap thông báo để mở lại: payload không đi qua
  // onNotificationTap mà nằm trong launch details.
  final launchChatId = await notificationService.consumeLaunchPayload();
  if (launchChatId != null && launchChatId.isNotEmpty) {
    openChatFromNotification(readRouter, launchChatId);
  }
}
