import 'package:chat_frontend/data/models/appointment.dart';
import 'package:chat_frontend/features/chat/widgets/appointment_calendar_tile.dart';
import 'package:chat_frontend/features/chat/widgets/appointment_context_menu.dart';
import 'package:chat_frontend/features/chat/widgets/appointment_detail_dialog.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_appointment.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 015 — Hiển thị nhắc hẹn sau khi tách hành động sang hộp thoại chi
/// tiết: thẻ trong khung chat chỉ còn nút "Xem chi tiết", bảng "Nhắc hẹn" hiện
/// dòng có khối lịch, sửa/huỷ nằm trong hộp thoại.
void main() {
  // Chủ nhật 05/07/2026 lúc 21:23 — trùng dữ liệu mẫu trong thiết kế.
  final sundayEvening = DateTime(2026, 7, 5, 21, 23).millisecondsSinceEpoch;

  Appointment appointment({
    String status = 'active',
    String creatorId = 'me',
    bool remindAll = true,
  }) => Appointment(
    id: 'a1',
    title: 'Họp team dự án',
    appointmentTime: sundayEvening,
    repeatType: 'none',
    status: status,
    creatorId: creatorId,
    remindAll: remindAll,
    assigneeIds: const [],
  );

  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  group('Thẻ nhắc hẹn trong khung chat', () {
    testWidgets(
      'Nhắc hẹn còn hiệu lực → tiêu đề + thời gian + nút "Xem chi tiết", '
      'không còn nút sửa/huỷ trên thẻ',
      (tester) async {
        await tester.pumpWidget(
          wrap(
            MessageBubbleAppointment(
              appointment: appointment(),
              onViewDetail: () {},
            ),
          ),
        );

        expect(find.text('Họp team dự án'), findsOneWidget);
        expect(find.text('CN 05/07/2026 lúc 21:23'), findsOneWidget);
        expect(find.text('Xem chi tiết'), findsOneWidget);
        expect(find.text('Sửa'), findsNothing);
        expect(find.text('Huỷ hẹn'), findsNothing);
      },
    );

    testWidgets('Chạm "Xem chi tiết" → gọi callback mở hộp thoại', (
      tester,
    ) async {
      // given
      var opened = 0;
      await tester.pumpWidget(
        wrap(
          MessageBubbleAppointment(
            appointment: appointment(),
            onViewDetail: () => opened++,
          ),
        ),
      );

      // when
      await tester.tap(find.text('Xem chi tiết'));
      await tester.pump();

      // then
      expect(opened, 1);
    });

    testWidgets('Nhắc hẹn đã huỷ → hiện nhãn "Đã huỷ" và icon chuông tắt', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          MessageBubbleAppointment(
            appointment: appointment(status: 'cancelled'),
            onViewDetail: () {},
          ),
        ),
      );

      expect(find.text('Đã huỷ'), findsOneWidget);
      expect(find.byIcon(Icons.alarm_off_rounded), findsOneWidget);
    });
  });

  group('Dòng nhắc hẹn trong bảng "Nhắc hẹn"', () {
    testWidgets('Hiện khối lịch thứ / ngày / tháng cạnh tiêu đề và giờ hẹn', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(AppointmentCalendarTile(appointment: appointment(), onTap: () {})),
      );

      expect(find.text('Chủ nhật'), findsOneWidget);
      expect(find.text('05'), findsOneWidget);
      expect(find.text('Tháng 7'), findsOneWidget);
      expect(find.text('Họp team dự án'), findsOneWidget);
      expect(find.text('CN 05/07/2026 lúc 21:23'), findsOneWidget);
    });

    testWidgets('Chạm dòng → gọi onTap để mở chi tiết', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        wrap(
          AppointmentCalendarTile(
            appointment: appointment(),
            onTap: () => tapped++,
          ),
        ),
      );

      await tester.tap(find.text('Họp team dự án'));
      await tester.pump();

      expect(tapped, 1);
    });

    testWidgets('Rê chuột vào dòng → hiện nút "…"; chạm nút → mở menu', (
      tester,
    ) async {
      // given — con trỏ chưa vào dòng thì nút "…" trong suốt
      Offset? menuAt;
      await tester.pumpWidget(
        wrap(
          AppointmentCalendarTile(
            appointment: appointment(),
            onTap: () {},
            onMenuRequested: (position) => menuAt = position,
          ),
        ),
      );
      expect(
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
        0,
        reason: 'nút "…" chỉ hiện khi con trỏ ở trong dòng',
      );

      // when — rê chuột vào dòng
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.text('Họp team dự án')));
      await tester.pumpAndSettle();

      // then — nút hiện ra và chạm vào thì báo vị trí để mở menu
      expect(
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
        1,
      );
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pump();
      expect(menuAt, isNotNull);
    });

    testWidgets('Nhấn giữ dòng (mobile, không có hover) → vẫn mở được menu', (
      tester,
    ) async {
      Offset? menuAt;
      await tester.pumpWidget(
        wrap(
          AppointmentCalendarTile(
            appointment: appointment(),
            onTap: () {},
            onMenuRequested: (position) => menuAt = position,
          ),
        ),
      );

      await tester.longPress(find.text('Họp team dự án'));
      await tester.pump();

      expect(menuAt, isNotNull);
    });

    testWidgets('Nhắc hẹn không cho thao tác → không có nút "…"', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(AppointmentCalendarTile(appointment: appointment(), onTap: () {})),
      );

      expect(find.byIcon(Icons.more_horiz), findsNothing);
    });
  });

  group('Menu ngữ cảnh nhắc hẹn', () {
    /// Mở menu từ một màn có nút; [onClosed] chạy khi menu đóng, kèm hành động
    /// người dùng chọn (null nếu bỏ qua).
    Future<void> openMenu(
      WidgetTester tester,
      void Function(AppointmentMenuAction? action) onClosed,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    onClosed(
                      await showAppointmentContextMenu(
                        context,
                        globalPosition: const Offset(200, 200),
                      ),
                    );
                  },
                  child: const Text('mở'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
    }

    testWidgets('Menu có đúng hai mục: sửa và huỷ nhắc hẹn', (tester) async {
      await openMenu(tester, (_) {});

      expect(find.text('Sửa nhắc hẹn'), findsOneWidget);
      expect(find.text('Huỷ nhắc hẹn'), findsOneWidget);
    });

    testWidgets('Chọn "Huỷ nhắc hẹn" → trả về AppointmentMenuAction.cancel', (
      tester,
    ) async {
      // given
      AppointmentMenuAction? picked;
      await openMenu(tester, (action) => picked = action);

      // when
      await tester.tap(find.text('Huỷ nhắc hẹn'));
      await tester.pumpAndSettle();

      // then
      expect(picked, AppointmentMenuAction.cancel);
    });

    testWidgets('Chạm ra ngoài → đóng menu, không chọn hành động nào', (
      tester,
    ) async {
      // given
      var closed = false;
      AppointmentMenuAction? picked;
      await openMenu(tester, (action) {
        closed = true;
        picked = action;
      });

      // when
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      // then
      expect(closed, isTrue);
      expect(picked, isNull);
    });
  });

  group('Hộp thoại chi tiết nhắc hẹn', () {
    testWidgets('Người tạo, nhắc hẹn còn hiệu lực → có nút Sửa và Huỷ hẹn; '
        'chọn Sửa trả về AppointmentDetailAction.edit', (tester) async {
      // given — mở hộp thoại từ một nút bấm để lấy giá trị trả về
      AppointmentDetailAction? action;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  action = await AppointmentDetailDialog.show(
                    context,
                    appointment: appointment(),
                    myUserId: 'me',
                  );
                },
                child: const Text('mở'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();

      // then — nội dung chi tiết đầy đủ
      expect(find.text('Chi tiết nhắc hẹn'), findsOneWidget);
      expect(find.text('Không lặp lại'), findsOneWidget);
      expect(find.text('Nhắc tất cả mọi người'), findsOneWidget);

      // when — chọn Sửa
      await tester.tap(find.text('Sửa'));
      await tester.pumpAndSettle();

      expect(action, AppointmentDetailAction.edit);
    });

    testWidgets('Không phải người tạo → chỉ có nút Đóng, không có Sửa / Huỷ', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          AppointmentDetailDialog(
            appointment: appointment(creatorId: 'someone-else'),
            myUserId: 'me',
          ),
        ),
      );

      expect(find.text('Đóng'), findsOneWidget);
      expect(find.text('Sửa'), findsNothing);
      expect(find.text('Huỷ hẹn'), findsNothing);
    });

    testWidgets('Nhắc hẹn đã huỷ → người tạo cũng không thấy nút Sửa / Huỷ', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          AppointmentDetailDialog(
            appointment: appointment(status: 'cancelled'),
            myUserId: 'me',
          ),
        ),
      );

      expect(find.text('Đã huỷ'), findsOneWidget);
      expect(find.text('Sửa'), findsNothing);
      expect(find.text('Huỷ hẹn'), findsNothing);
    });
  });
}
