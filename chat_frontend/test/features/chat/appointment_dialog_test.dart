import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/core/theme/app_colors.dart';
import 'package:chat_frontend/features/chat/widgets/appointment_dialog.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  Future<void> pumpDialog(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(body: AppointmentDialog(myUserId: 'u_test')),
      ),
    );
  }

  group('AppointmentDialog', () {
    testWidgets(
      'render mặc định không tràn layout + chip thời gian trên 1 dòng',
      (tester) async {
        await pumpDialog(tester);

        // Các chip chọn nhanh đều hiển thị (một dòng, dùng Expanded nên không tràn)
        expect(find.text('15 phút'), findsOneWidget);
        expect(find.text('30 phút'), findsOneWidget);
        expect(find.text('9:00 mai'), findsOneWidget);
        expect(find.text('Khác'), findsOneWidget);

        // Không còn mục "Đối tượng nhắc nhở"
        expect(find.text('Đối tượng nhắc nhở'), findsNothing);
      },
    );

    testWidgets('bấm chip "Khác" → bung lịch inline (hiện tháng + thứ)', (
      tester,
    ) async {
      await pumpDialog(tester);

      // Lịch chưa hiện ban đầu
      expect(find.textContaining('Tháng'), findsNothing);

      await tester.tap(find.text('Khác'));
      await tester.pumpAndSettle();

      // Lịch inline đã bung: header tháng + hàng thứ
      expect(find.textContaining('Tháng'), findsOneWidget);
      expect(find.text('CN'), findsOneWidget);
      expect(find.text('T7'), findsOneWidget);
    });

    testWidgets('bấm ô ngày giờ → cũng bung lịch, bấm lần nữa → thu lại', (
      tester,
    ) async {
      await pumpDialog(tester);

      // Ô ngày giờ có icon lịch — tap để mở
      await tester.tap(find.byIcon(Icons.calendar_today_outlined));
      await tester.pumpAndSettle();
      expect(find.textContaining('Tháng'), findsOneWidget);

      // Tap lại (icon thu gọn) để đóng
      await tester.tap(find.byIcon(Icons.expand_less));
      await tester.pumpAndSettle();
      expect(find.textContaining('Tháng'), findsNothing);
    });

    testWidgets(
      'lịch mở trên màn thấp → header và nút hành động vẫn nằm trong dialog',
      (tester) async {
        tester.view.physicalSize = const Size(900, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await pumpDialog(tester);
        await tester.tap(find.text('Khác'));
        await tester.pumpAndSettle();

        // Header + nút hành động nằm ngoài vùng cuộn nên vẫn thấy và bấm được
        // (2 kết quả: tiêu đề dialog và nhãn nút submit — cùng chữ)
        expect(find.text('Tạo nhắc hẹn').hitTestable(), findsNWidgets(2));
        expect(find.byType(ElevatedButton).hitTestable(), findsOneWidget);

        // Lịch vẫn thao tác được: nút "Xong" trong lịch không bị tràn khỏi khung
        expect(find.text('Xong').hitTestable(), findsOneWidget);
      },
    );

    testWidgets('lưới ngày chỉ vẽ đúng số tuần của tháng (không hàng thừa)', (
      tester,
    ) async {
      await pumpDialog(tester);
      await tester.tap(find.text('Khác'));
      await tester.pumpAndSettle();

      final grid = tester.widget<Column>(
        find.byKey(const Key('appointment-days-grid')),
      );
      final now = DateTime.now();
      final firstOfMonth = DateTime(now.year, now.month, 1);
      final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
      final expectedWeeks = ((firstOfMonth.weekday % 7 + daysInMonth) / 7)
          .ceil();

      expect(grid.children.length, expectedWeeks);
      expect(expectedWeeks, lessThanOrEqualTo(6));
    });

    testWidgets('bấm "Khác" khi đã có giá trị → chip "Khác" sáng lên', (
      tester,
    ) async {
      await pumpDialog(tester);

      // Mặc định chip "30 phút" đang sáng, đã có sẵn thời gian nhắc
      Color? chipColor(String label) =>
          tester.widget<Text>(find.text(label)).style?.color;
      expect(chipColor('30 phút'), AppColors.brandBlue);

      await tester.tap(find.text('Khác'));
      await tester.pumpAndSettle();

      expect(chipColor('Khác'), AppColors.brandBlue);
      expect(chipColor('30 phút'), isNot(AppColors.brandBlue));
    });

    // Cùng một dialog chạy trên web, desktop và mobile — kiểm mọi khổ màn hay
    // gặp để đổi bố cục không làm tràn hoặc che nút ở máy nhỏ.
    const screens = <String, Size>{
      'Android nhỏ 360x640': Size(360, 640),
      'iPhone SE 375x667': Size(375, 667),
      'Màn rất hẹp 320x568': Size(320, 568),
      'Tablet 768x1024': Size(768, 1024),
      'Desktop 1280x800': Size(1280, 800),
    };

    for (final screen in screens.entries) {
      testWidgets('${screen.key}: mở lịch không tràn, vẫn bấm được nút', (
        tester,
      ) async {
        tester.view.physicalSize = screen.value;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await pumpDialog(tester);
        await tester.tap(find.text('Khác'));
        await tester.pumpAndSettle();

        expect(
          tester.takeException(),
          isNull,
          reason: 'bố cục không được tràn ở ${screen.key}',
        );

        // Dialog nằm gọn trong màn hình
        final dialogRect = tester.getRect(find.byType(Dialog));
        expect(dialogRect.width, lessThanOrEqualTo(screen.value.width));

        // Lịch mở nhưng nút tạo và nút "Xong" vẫn chạm được
        expect(find.byType(ElevatedButton).hitTestable(), findsOneWidget);
        expect(find.text('Xong').hitTestable(), findsOneWidget);
      });
    }

    testWidgets('dưới lịch là ô "Giờ nhắc" + nút "Xong" đóng lịch', (
      tester,
    ) async {
      await pumpDialog(tester);
      await tester.tap(find.text('Khác'));
      await tester.pumpAndSettle();

      // Không lặp lại ô "Ngày" chỉ-đọc vì ô phía trên đã hiện đủ ngày giờ
      expect(find.text('Ngày'), findsNothing);
      expect(find.text('Giờ nhắc'), findsOneWidget);

      await tester.tap(find.text('Xong'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Tháng'), findsNothing);
    });
  });
}
