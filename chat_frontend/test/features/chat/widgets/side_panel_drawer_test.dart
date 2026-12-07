import 'package:chat_frontend/features/chat/widgets/side_panel_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

Future<void> _pumpDrawer(
  WidgetTester tester, {
  required double areaWidth,
  required VoidCallback onDismiss,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Center(
        child: SizedBox(
          width: areaWidth,
          height: 600,
          child: SidePanelDrawer(
            panelWidth: 330,
            onDismiss: onDismiss,
            child: const Center(child: Text('nội dung panel')),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Size _panelSize(WidgetTester tester) =>
    tester.getSize(find.byType(Material).last);

void main() {
  group('SidePanelDrawer', () {
    // FR-009: bấm vùng tối → đóng.
    testWidgets('Bấm vùng tối bên trái panel → gọi onDismiss', (tester) async {
      var dismissCount = 0;
      await _pumpDrawer(
        tester,
        areaWidth: 800,
        onDismiss: () => dismissCount++,
      );

      final scrim = find.byKey(const ValueKey('side-panel-drawer-scrim'));
      await tester.tapAt(tester.getTopLeft(scrim) + const Offset(20, 20));

      expect(dismissCount, 1);
    });

    testWidgets('Bấm bên trong panel → không đóng', (tester) async {
      var dismissCount = 0;
      await _pumpDrawer(
        tester,
        areaWidth: 800,
        onDismiss: () => dismissCount++,
      );

      await tester.tap(find.text('nội dung panel'));

      expect(dismissCount, 0);
    });

    testWidgets('Vùng chứa rộng → panel đúng chiều rộng mong muốn', (
      tester,
    ) async {
      await _pumpDrawer(tester, areaWidth: 800, onDismiss: () {});

      expect(_panelSize(tester).width, 330);
    });

    // Edge case: cửa sổ rất hẹp — vẫn chừa một dải để bấm ra ngoài.
    testWidgets('Vùng chứa hẹp 300px → panel bị kẹp còn 90% (270px)', (
      tester,
    ) async {
      await _pumpDrawer(tester, areaWidth: 300, onDismiss: () {});

      expect(_panelSize(tester).width, 270);
    });
  });
}
