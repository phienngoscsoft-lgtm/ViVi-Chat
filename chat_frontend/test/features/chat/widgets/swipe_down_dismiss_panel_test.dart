import 'package:chat_frontend/features/chat/widgets/swipe_down_dismiss_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

const _panelKey = Key('panel');

Future<void> _pumpPanel(WidgetTester tester, VoidCallback onDismissed) {
  return tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: SwipeDownDismissPanel(
            key: _panelKey,
            height: 300,
            onDismissed: onDismissed,
            child: const ColoredBox(color: Colors.white),
          ),
        ),
      ),
    ),
  );
}

/// Panel chứa danh sách cuộn dọc dài hơn khung — giống lưới emoji / lưới ảnh.
Future<void> _pumpScrollablePanel(
  WidgetTester tester,
  VoidCallback onDismissed,
) {
  return tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: SwipeDownDismissPanel(
            key: _panelKey,
            height: 300,
            onDismissed: onDismissed,
            child: ListView(
              children: [
                for (var i = 0; i < 30; i++)
                  SizedBox(height: 40, child: Text('Ô $i')),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

double _panelHeight(WidgetTester tester) =>
    tester.getSize(find.byKey(_panelKey)).height;

void main() {
  testWidgets('Đang kéo xuống → panel thụt theo ngón tay', (tester) async {
    await _pumpPanel(tester, () {});

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(_panelKey)),
    );
    await gesture.moveBy(const Offset(0, 20)); // vượt ngưỡng slop
    await gesture.moveBy(const Offset(0, 100));
    await tester.pump();

    expect(_panelHeight(tester), lessThan(300));
    expect(_panelHeight(tester), greaterThan(150));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('Kéo một đoạn ngắn rồi thả → đóng panel', (tester) async {
    var dismissed = false;
    await _pumpPanel(tester, () => dismissed = true);

    // 80px: ngắn hơn nhiều so với chiều cao panel (300) nhưng đã rõ ý định.
    await tester.timedDrag(
      find.byKey(_panelKey),
      const Offset(0, 80),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();

    expect(dismissed, isTrue);
  });

  testWidgets('Hất nhanh xuống dù kéo ngắn → đóng panel', (tester) async {
    var dismissed = false;
    await _pumpPanel(tester, () => dismissed = true);

    await tester.fling(find.byKey(_panelKey), const Offset(0, 60), 1500);
    await tester.pumpAndSettle();

    expect(dismissed, isTrue);
  });

  testWidgets('Nhích tay vài điểm ảnh rồi thả chậm → panel bật về', (
    tester,
  ) async {
    var dismissed = false;
    await _pumpPanel(tester, () => dismissed = true);

    // 30px, trong đó 18px đầu là touch slop — quãng này chỉ là tay run.
    await tester.timedDrag(
      find.byKey(_panelKey),
      const Offset(0, 30),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();

    expect(dismissed, isFalse);
    expect(_panelHeight(tester), 300);
  });

  testWidgets(
    'Danh sách bên trong chưa ở đỉnh → vuốt xuống chỉ cuộn, không đóng',
    (tester) async {
      var dismissed = false;
      await _pumpScrollablePanel(tester, () => dismissed = true);
      // đưa danh sách xuống giữa để nó còn chỗ cuộn ngược lên
      await tester.drag(find.byType(ListView), const Offset(0, -200));
      await tester.pumpAndSettle();

      await tester.timedDrag(
        find.byType(ListView),
        const Offset(0, 150),
        const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();

      expect(dismissed, isFalse);
      expect(_panelHeight(tester), 300);
    },
  );

  testWidgets('Danh sách đã ở đỉnh → kéo tiếp xuống thì đóng panel', (
    tester,
  ) async {
    var dismissed = false;
    await _pumpScrollablePanel(tester, () => dismissed = true);

    await tester.timedDrag(
      find.byType(ListView),
      const Offset(0, 80),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();

    expect(dismissed, isTrue);
  });

  testWidgets('Panel bị tháo giữa lúc đang đóng → không văng lỗi', (
    tester,
  ) async {
    var dismissed = false;
    Widget build(bool show) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: show
            ? SwipeDownDismissPanel(
                key: _panelKey,
                height: 300,
                onDismissed: () => dismissed = true,
                child: const ColoredBox(color: Color(0xFFFFFFFF)),
              )
            : const SizedBox.shrink(),
      ),
    );

    await tester.pumpWidget(build(true));
    await tester.fling(find.byKey(_panelKey), const Offset(0, 60), 1500);
    await tester.pump(const Duration(milliseconds: 50)); // đang trượt xuống
    await tester.pumpWidget(build(false)); // parent tháo panel giữa chừng
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(dismissed, isFalse);
  });
}
