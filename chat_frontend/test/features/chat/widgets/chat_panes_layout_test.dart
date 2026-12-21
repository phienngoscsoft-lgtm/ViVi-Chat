import 'package:chat_frontend/core/layout/responsive.dart';
import 'package:chat_frontend/features/chat/widgets/chat_panes_layout.dart';
import 'package:chat_frontend/features/chat/widgets/side_panel_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

// Kiểu Viber: phần điều hướng nằm trên đầu cột danh sách, không còn là cột dọc.
const _navRail = SizedBox(key: ValueKey('fake-nav-rail'), height: 80);
const _sidebar = Text('danh sách hội thoại');
const _sidePanel = Text('thông tin hội thoại');

/// Khung chat giả có state riêng — dùng để phát hiện khung bị dựng lại.
class _FakeChatPane extends StatefulWidget {
  const _FakeChatPane();

  @override
  State<_FakeChatPane> createState() => _FakeChatPaneState();
}

class _FakeChatPaneState extends State<_FakeChatPane> {
  final draftController = TextEditingController();

  @override
  void dispose() {
    draftController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      TextField(key: const ValueKey('draft'), controller: draftController);
}

Future<void> _pumpLayout(
  WidgetTester tester, {
  required double width,
  required PaneLayout paneLayout,
  bool atConversationsRoot = false,
  bool panelOpen = false,
  VoidCallback? onDismissSidePanel,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: ChatPanesLayout(
          paneLayout: paneLayout,
          navRail: _navRail,
          sidebar: _sidebar,
          content: const _FakeChatPane(),
          sidePanel: panelOpen ? _sidePanel : null,
          showSidebarInSinglePane: atConversationsRoot,
          onDismissSidePanel: onDismissSidePanel,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  group('Một khung — cửa sổ hẹp (US2)', () {
    // FR-004, FR-007
    testWidgets(
      'Đang ở /conversations → nav rail + danh sách, không có khung chat',
      (tester) async {
        await _pumpLayout(
          tester,
          width: 600,
          paneLayout: PaneLayout.singlePane,
          atConversationsRoot: true,
        );

        expect(find.byKey(const ValueKey('fake-nav-rail')), findsOneWidget);
        expect(find.text('danh sách hội thoại'), findsOneWidget);
        expect(find.byType(_FakeChatPane), findsNothing);
      },
    );

    testWidgets(
      'Đang mở hội thoại → chỉ khung chat (không danh sách, không đầu cột)',
      (tester) async {
        await _pumpLayout(
          tester,
          width: 600,
          paneLayout: PaneLayout.singlePane,
        );

        expect(find.byKey(const ValueKey('fake-nav-rail')), findsNothing);
        expect(find.byType(_FakeChatPane), findsOneWidget);
        expect(find.text('danh sách hội thoại'), findsNothing);
      },
    );
  });

  group('Đổi chế độ khi kéo cửa sổ (FR-006, SC-003)', () {
    testWidgets(
      '900 → 600 → 1300px: tin đang soạn trong khung chat còn nguyên',
      (tester) async {
        // given — đang soạn dở ở chế độ danh sách + chat
        await _pumpLayout(
          tester,
          width: 900,
          paneLayout: PaneLayout.listAndChat,
        );
        await tester.enterText(
          find.byKey(const ValueKey('draft')),
          'đang gõ dở',
        );
        final stateBefore = tester.state(find.byType(_FakeChatPane));

        // when — thu hẹp thành một khung rồi kéo rộng có panel nằm cạnh
        await _pumpLayout(
          tester,
          width: 600,
          paneLayout: PaneLayout.singlePane,
        );
        await _pumpLayout(
          tester,
          width: 1300,
          paneLayout: PaneLayout.listChatAndSidePanel,
          panelOpen: true,
        );

        // then
        expect(
          tester.state(find.byType(_FakeChatPane)),
          same(stateBefore),
          reason: 'khung chat không được dựng lại khi đổi chế độ',
        );
        expect(find.text('đang gõ dở'), findsOneWidget);
      },
    );

    testWidgets('Mở rồi đóng ngăn kéo không dựng lại khung chat', (
      tester,
    ) async {
      await _pumpLayout(
        tester,
        width: 1000,
        paneLayout: PaneLayout.listAndChat,
      );
      final stateBefore = tester.state(find.byType(_FakeChatPane));

      await _pumpLayout(
        tester,
        width: 1000,
        paneLayout: PaneLayout.listAndChat,
        panelOpen: true,
      );
      await _pumpLayout(
        tester,
        width: 1000,
        paneLayout: PaneLayout.listAndChat,
      );

      expect(tester.state(find.byType(_FakeChatPane)), same(stateBefore));
    });
  });

  group('Panel thông tin (US3)', () {
    // FR-003, FR-008
    testWidgets('Cửa sổ vừa 1000px, panel mở → ngăn kéo phủ khung chat', (
      tester,
    ) async {
      await _pumpLayout(
        tester,
        width: 1000,
        paneLayout: PaneLayout.listAndChat,
        panelOpen: true,
      );

      expect(find.byType(SidePanelDrawer), findsOneWidget);
      expect(find.byKey(const ValueKey('side-panel')), findsNothing);
      expect(
        tester.getTopLeft(find.byType(SidePanelDrawer)).dx,
        greaterThanOrEqualTo(ChatPanesLayout.sidebarWidth),
        reason: 'ngăn kéo không được phủ cột danh sách',
      );
    });

    // FR-002
    testWidgets(
      'Cửa sổ rộng 1300px, panel mở → cột bên phải, không có vùng tối',
      (tester) async {
        await _pumpLayout(
          tester,
          width: 1300,
          paneLayout: PaneLayout.listChatAndSidePanel,
          panelOpen: true,
        );

        expect(find.byKey(const ValueKey('side-panel')), findsOneWidget);
        expect(find.byType(SidePanelDrawer), findsNothing);
      },
    );

    // FR-009
    testWidgets('Bấm vùng tối của ngăn kéo → gọi đóng panel', (tester) async {
      var dismissCount = 0;
      await _pumpLayout(
        tester,
        width: 1000,
        paneLayout: PaneLayout.listAndChat,
        panelOpen: true,
        onDismissSidePanel: () => dismissCount++,
      );

      final scrim = find.byKey(const ValueKey('side-panel-drawer-scrim'));
      await tester.tapAt(tester.getTopLeft(scrim) + const Offset(10, 10));

      expect(dismissCount, 1);
    });

    // FR-009
    testWidgets('Nhấn Esc khi focus trong ngăn kéo → gọi đóng panel', (
      tester,
    ) async {
      var dismissCount = 0;
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: ChatPanesLayout(
              paneLayout: PaneLayout.listAndChat,
              navRail: _navRail,
              sidebar: _sidebar,
              content: const SizedBox.shrink(),
              sidePanel: const Focus(autofocus: true, child: _sidePanel),
              onDismissSidePanel: () => dismissCount++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);

      expect(dismissCount, 1);
    });
  });
}
