import 'package:chat_frontend/features/chat/widgets/more_actions_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  testWidgets(
    'Render các item; chỉ Bình chọn "Sắp ra mắt" khi thiếu onCreatePoll',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: MoreActionsMenu(
              onPickContact: () {},
              onCreateAppointment: () {},
              onCreateNote: () {},
              onStartVoiceRecord: () {},
              onShareLocation: () {},
            ),
          ),
        ),
      );
      expect(find.text('Chia sẻ danh thiếp'), findsOneWidget);
      expect(find.text('Tin nhắn thoại'), findsOneWidget);
      expect(find.text('Vị trí'), findsOneWidget);
      expect(find.text('Bình chọn'), findsOneWidget);
      expect(find.text('Tạo nhắc hẹn'), findsOneWidget);
      expect(find.text('Tạo ghi chú'), findsOneWidget);
      // Vị trí đã active; chỉ Bình chọn còn "Sắp ra mắt" (không truyền onCreatePoll).
      expect(find.text('Sắp ra mắt'), findsOneWidget);
    },
  );

  testWidgets('Tap "Chia sẻ danh thiếp" → callback fire + Navigator.pop', (
    tester,
  ) async {
    var called = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                child: const Text('open'),
                onPressed: () => MoreActionsMenu.open(
                  context: ctx,
                  onPickContact: () => called = true,
                  onCreateAppointment: () {},
                  onCreateNote: () {},
                  onStartVoiceRecord: () {},
                  onShareLocation: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chia sẻ danh thiếp'));
    await tester.pumpAndSettle();
    expect(called, true);
    expect(find.text('Vị trí'), findsNothing);
  });

  testWidgets('Tap "Vị trí" → onShareLocation fire + Navigator.pop', (
    tester,
  ) async {
    var called = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                child: const Text('open'),
                onPressed: () => MoreActionsMenu.open(
                  context: ctx,
                  onPickContact: () {},
                  onCreateAppointment: () {},
                  onCreateNote: () {},
                  onStartVoiceRecord: () {},
                  onShareLocation: () => called = true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vị trí'));
    await tester.pumpAndSettle();
    expect(called, true);
    expect(find.text('Chia sẻ danh thiếp'), findsNothing);
  });

  testWidgets('Tap "Tạo ghi chú" → onCreateNote fire + Navigator.pop', (
    tester,
  ) async {
    var called = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                child: const Text('open'),
                onPressed: () => MoreActionsMenu.open(
                  context: ctx,
                  onPickContact: () {},
                  onCreateAppointment: () {},
                  onCreateNote: () => called = true,
                  onStartVoiceRecord: () {},
                  onShareLocation: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo ghi chú'));
    await tester.pumpAndSettle();
    expect(called, true);
    expect(find.text('Vị trí'), findsNothing);
  });

  testWidgets('Có onCreatePoll → Bình chọn active, tap fire callback', (
    tester,
  ) async {
    var called = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                child: const Text('open'),
                onPressed: () => MoreActionsMenu.open(
                  context: ctx,
                  onPickContact: () {},
                  onCreateAppointment: () {},
                  onCreateNote: () {},
                  onStartVoiceRecord: () {},
                  onShareLocation: () {},
                  onCreatePoll: () => called = true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // Không còn "Sắp ra mắt" vì cả Vị trí và Bình chọn đều active.
    expect(find.text('Sắp ra mắt'), findsNothing);
    await tester.tap(find.text('Bình chọn'));
    await tester.pumpAndSettle();
    expect(called, true);
  });

  testWidgets('Có anchor → menu bung LÊN TRÊN nút và căn mép trái với nút', (
    tester,
  ) async {
    // given — nút "..." giả lập ở gần đáy màn hình test (800x600).
    const anchor = Rect.fromLTWH(120, 540, 40, 40);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                child: const Text('open'),
                onPressed: () => MoreActionsMenu.open(
                  context: ctx,
                  anchor: anchor,
                  onPickContact: () {},
                  onCreateAppointment: () {},
                  onCreateNote: () {},
                  onStartVoiceRecord: () {},
                  onShareLocation: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // when
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // then — thẻ menu nằm hẳn trên nút, mép trái trùng mép trái nút.
    final menuRect = tester.getRect(find.byType(MoreActionsMenu));
    expect(menuRect.left, anchor.left);
    expect(
      menuRect.bottom,
      lessThanOrEqualTo(anchor.top),
      reason: 'menu phải nằm phía trên nút "...", không đè lên nút',
    );
  });

  testWidgets('Nút sát đỉnh màn hình → menu lật xuống dưới nút', (
    tester,
  ) async {
    const anchor = Rect.fromLTWH(20, 4, 40, 40);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                child: const Text('open'),
                onPressed: () => MoreActionsMenu.open(
                  context: ctx,
                  anchor: anchor,
                  onPickContact: () {},
                  onCreateAppointment: () {},
                  onCreateNote: () {},
                  onStartVoiceRecord: () {},
                  onShareLocation: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final menuRect = tester.getRect(find.byType(MoreActionsMenu));
    expect(menuRect.top, greaterThanOrEqualTo(anchor.bottom));
  });
}
