import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/data/models/appointment.dart';
import 'package:chat_frontend/features/chat/widgets/appointment_calendar_tile.dart';
import 'package:chat_frontend/features/chat/widgets/appointment_repeat_badge.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_appointment.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  Appointment buildAppointment({
    required String repeatType,
    String status = 'active',
  }) => Appointment(
    id: 'a1',
    title: 'Họp thời gian',
    appointmentTime: DateTime.now()
        .add(const Duration(hours: 2))
        .millisecondsSinceEpoch,
    repeatType: repeatType,
    status: status,
    creatorId: 'u1',
    remindAll: true,
    assigneeIds: const [],
  );

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(body: Center(child: child)),
    ),
  );

  group('AppointmentRepeatBadge', () {
    testWidgets('mỗi kiểu lặp cho ra đúng nhãn', (tester) async {
      const expected = {
        'none': 'Một lần',
        'daily': 'Hàng ngày',
        'weekly': 'Hàng tuần',
        'monthly': 'Hàng tháng',
      };

      for (final entry in expected.entries) {
        await pump(tester, AppointmentRepeatBadge(repeatType: entry.key));
        expect(
          find.text(entry.value),
          findsOneWidget,
          reason: 'repeatType "${entry.key}" phải hiện "${entry.value}"',
        );
      }
    });

    testWidgets('nhắc một lần dùng icon repeat_one, lặp dùng icon repeat', (
      tester,
    ) async {
      await pump(tester, const AppointmentRepeatBadge(repeatType: 'none'));
      expect(find.byIcon(Icons.repeat_one_rounded), findsOneWidget);

      await pump(tester, const AppointmentRepeatBadge(repeatType: 'weekly'));
      expect(find.byIcon(Icons.repeat_rounded), findsOneWidget);
    });
  });

  group('Khổ màn hẹp', () {
    testWidgets('thẻ chat và dòng bảng không tràn ở màn 320x568', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await pump(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MessageBubbleAppointment(
              appointment: buildAppointment(repeatType: 'monthly'),
              onViewDetail: () {},
            ),
            AppointmentCalendarTile(
              appointment: buildAppointment(
                repeatType: 'weekly',
                status: 'cancelled',
              ),
              onTap: () {},
            ),
          ],
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Hàng tháng'), findsOneWidget);
      expect(find.text('Hàng tuần'), findsOneWidget);
    });
  });

  group('Nơi hiển thị huy hiệu lặp', () {
    testWidgets('thẻ nhắc hẹn trong khung chat hiện kiểu lặp', (tester) async {
      await pump(
        tester,
        MessageBubbleAppointment(
          appointment: buildAppointment(repeatType: 'daily'),
        ),
      );

      expect(find.text('Hàng ngày'), findsOneWidget);
    });

    testWidgets('dòng trong bảng "Nhắc hẹn" hiện kiểu lặp cạnh trạng thái', (
      tester,
    ) async {
      await pump(
        tester,
        SizedBox(
          width: 360,
          child: AppointmentCalendarTile(
            appointment: buildAppointment(
              repeatType: 'monthly',
              status: 'cancelled',
            ),
            onTap: () {},
          ),
        ),
      );

      expect(find.text('Hàng tháng'), findsOneWidget);
      expect(find.text('Đã huỷ'), findsOneWidget);
    });
  });
}
