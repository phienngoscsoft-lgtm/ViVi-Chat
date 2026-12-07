import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/features/chat/state/appointment_alerts_state.dart';
import 'package:chat_frontend/features/chat/widgets/appointment_alert_banner.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Nhắc hẹn tới giờ được báo động theo luật riêng, không dùng luật của tin nhắn
/// ("đang xem hội thoại thì thôi báo") — xem global_chat_listener.
void main() {
  AppointmentAlert buildAlert({
    String appointmentId = 'a_1',
    String chatId = 'room_1',
    String title = 'Họp thời gian',
  }) => AppointmentAlert(
    appointmentId: appointmentId,
    title: title,
    chatId: chatId,
    isRoom: true,
    contextName: 'Copy Home',
    firedAt: DateTime(2026, 8, 23, 8, 26),
  );

  group('AppointmentReminderEvent.fromJson', () {
    test('parse đầy đủ payload appointment.reminder', () {
      final event = AppointmentReminderEvent.fromJson({
        'type': 'appointment.reminder',
        'appointmentId': 'a_1',
        'title': 'Họp thời gian',
        'chatId': 'room_1',
        'isRoom': true,
        'contextName': 'Copy Home',
        'at': 1700000000000,
      });

      expect(event.appointmentId, 'a_1');
      expect(event.title, 'Họp thời gian');
      expect(event.chatId, 'room_1');
      expect(event.isRoom, isTrue);
      expect(event.contextName, 'Copy Home');
      expect(event.at, 1700000000000);
      expect(event.avatarUrl, isNull);
    });

    test(
      'payload có avatarUrl → giữ lại để thông báo hệ thống hiện avatar hội thoại',
      () {
        final event = AppointmentReminderEvent.fromJson({
          'type': 'appointment.reminder',
          'appointmentId': 'a_1',
          'title': 'Họp thời gian',
          'chatId': 'room_1',
          'isRoom': true,
          'contextName': 'Copy Home',
          'at': 1700000000000,
          'avatarUrl': 'http://cdn/avatars/room/k1/64.png',
        });

        expect(event.avatarUrl, 'http://cdn/avatars/room/k1/64.png');
      },
    );
  });

  group('AppointmentAlertsNotifier', () {
    late ProviderContainer container;

    setUp(() => container = ProviderContainer());
    tearDown(() => container.dispose());

    test('thêm cảnh báo → nằm lại trong state cho tới khi bị gỡ', () {
      final notifier = container.read(appointmentAlertsProvider.notifier);

      notifier.add(buildAlert());
      expect(container.read(appointmentAlertsProvider), hasLength(1));

      notifier.dismiss('a_1');
      expect(container.read(appointmentAlertsProvider), isEmpty);
    });

    test('cùng một nhắc hẹn tới hai lần (replay) → chỉ giữ một', () {
      final notifier = container.read(appointmentAlertsProvider.notifier);

      notifier.add(buildAlert());
      notifier.add(buildAlert(title: 'Bản replay'));

      final alerts = container.read(appointmentAlertsProvider);
      expect(alerts, hasLength(1));
      expect(alerts.single.title, 'Họp thời gian');
    });

    test('cảnh báo mới nhất đứng đầu', () {
      final notifier = container.read(appointmentAlertsProvider.notifier);

      notifier.add(buildAlert(appointmentId: 'a_1', title: 'Cũ'));
      notifier.add(buildAlert(appointmentId: 'a_2', title: 'Mới'));

      expect(container.read(appointmentAlertsProvider).first.title, 'Mới');
    });
  });

  group('AppointmentAlertBanner', () {
    Future<ProviderContainer> pumpBanner(
      WidgetTester tester, {
      required String chatId,
      List<AppointmentAlert> alerts = const [],
    }) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      for (final alert in alerts) {
        container.read(appointmentAlertsProvider.notifier).add(alert);
      }
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Scaffold(body: AppointmentAlertBanner(chatId: chatId)),
          ),
        ),
      );
      return container;
    }

    testWidgets('không có nhắc hẹn → không chiếm chỗ', (tester) async {
      await pumpBanner(tester, chatId: 'room_1');

      expect(find.text('Nhắc hẹn'), findsNothing);
      expect(tester.getSize(find.byType(AppointmentAlertBanner)), Size.zero);
    });

    testWidgets('nhắc hẹn của hội thoại đang mở → hiện dải + tiêu đề', (
      tester,
    ) async {
      await pumpBanner(tester, chatId: 'room_1', alerts: [buildAlert()]);

      expect(find.text('Nhắc hẹn'), findsOneWidget);
      expect(find.text('Họp thời gian'), findsOneWidget);
      expect(find.byIcon(Icons.alarm_rounded), findsOneWidget);
    });

    testWidgets('nhắc hẹn của hội thoại khác → không hiện ở đây', (
      tester,
    ) async {
      await pumpBanner(
        tester,
        chatId: 'room_1',
        alerts: [buildAlert(chatId: 'room_2')],
      );

      expect(find.text('Họp thời gian'), findsNothing);
    });

    testWidgets('bấm "Đã xem" → dải biến mất', (tester) async {
      final container = await pumpBanner(
        tester,
        chatId: 'room_1',
        alerts: [buildAlert()],
      );

      await tester.tap(find.text('Đã xem'));
      await tester.pumpAndSettle();

      expect(find.text('Họp thời gian'), findsNothing);
      expect(container.read(appointmentAlertsProvider), isEmpty);
    });

    testWidgets('nhiều nhắc hẹn cùng hội thoại → gộp phần còn lại vào nhãn', (
      tester,
    ) async {
      await pumpBanner(
        tester,
        chatId: 'room_1',
        alerts: [
          buildAlert(appointmentId: 'a_1', title: 'Cũ'),
          buildAlert(appointmentId: 'a_2', title: 'Mới'),
        ],
      );

      expect(find.text('Nhắc hẹn (+1 nhắc hẹn khác)'), findsOneWidget);
      expect(find.text('Mới'), findsOneWidget);
    });
  });
}
