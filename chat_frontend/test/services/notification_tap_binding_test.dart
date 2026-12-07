import 'package:chat_frontend/services/notification_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:chat_frontend/services/notification_tap_binding.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Tap thông báo hệ thống trên PC (desktop/web): trước đây chỉ đưa cửa sổ lên
/// mà đứng nguyên màn hình đang mở vì không nền tảng nào gán
/// `onNotificationTap` ngoài nhánh push của mobile.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<GoRouter> pumpAppAt(WidgetTester tester, String location) async {
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('splash')),
        ),
        GoRoute(
          path: '/conversations',
          builder: (_, _) => const Scaffold(body: Text('conversations')),
        ),
        GoRoute(
          path: '/chat/:peerId',
          builder: (_, _) => const Scaffold(body: Text('chat')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        routerConfig: router,
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  group('bindNotificationTapToChatNavigation', () {
    testWidgets(
      'Tap thông báo khi app đang mở ở danh sách → đẩy đúng hội thoại',
      (tester) async {
        // given
        final router = await pumpAppAt(tester, '/conversations');
        final notificationService = NotificationService();
        await bindNotificationTapToChatNavigation(
          notificationService: notificationService,
          readRouter: () => router,
        );

        // when — thông báo mang payload là chatId
        notificationService.onNotificationTap!('u_peer');
        await tester.pumpAndSettle();

        // then
        expect(router.state.uri.path, '/chat/u_peer');
      },
    );

    testWidgets('chatId rỗng → không điều hướng đi đâu', (tester) async {
      // given
      final router = await pumpAppAt(tester, '/conversations');
      final notificationService = NotificationService();
      await bindNotificationTapToChatNavigation(
        notificationService: notificationService,
        readRouter: () => router,
      );

      // when
      notificationService.onNotificationTap!('');
      await tester.pumpAndSettle();

      // then
      expect(router.state.uri.path, '/conversations');
    });
  });

  group('Mở lạnh từ thông báo', () {
    const localNotificationsChannel = MethodChannel(
      'dexterous.com/flutter/local_notifications',
    );

    setUp(() {
      // Unit test không chạy plugin registrant nên `instance` (late static)
      // chưa được gán. Bản Android vì `defaultTargetPlatform` trong
      // flutter_test luôn là android, bất kể máy đang chạy test là gì.
      FlutterLocalNotificationsPlatform.instance =
          AndroidFlutterLocalNotificationsPlugin();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(localNotificationsChannel, (call) async {
            if (call.method == 'getNotificationAppLaunchDetails') {
              return <dynamic, dynamic>{
                'notificationLaunchedApp': true,
                'notificationResponse': <dynamic, dynamic>{
                  'notificationId': 1,
                  'payload': 'u_peer',
                  'notificationResponseType': 0,
                },
              };
            }
            return null;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(localNotificationsChannel, null);
    });

    testWidgets(
      'App bị tắt hẳn, người dùng tap thông báo để mở lại → vào đúng hội thoại',
      (tester) async {
        // given — app vừa dựng xong, payload nằm trong launch details
        final router = await pumpAppAt(tester, '/conversations');

        // when
        await bindNotificationTapToChatNavigation(
          notificationService: NotificationService(),
          readRouter: () => router,
        );
        await tester.pumpAndSettle();

        // then
        expect(router.state.uri.path, '/chat/u_peer');
      },
    );
  });

  group('openChatFromNotification', () {
    testWidgets('App còn ở splash → đợi splash vào màn chính rồi mới đẩy', (
      tester,
    ) async {
      // given
      final router = await pumpAppAt(tester, '/');

      // when
      openChatFromNotification(() => router, 'r_room');
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/', reason: 'chưa đẩy khi còn splash');
      router.go('/conversations');
      await tester.pumpAndSettle();

      // then
      expect(router.state.uri.path, '/chat/r_room');
    });
  });
}
