import 'package:chat_frontend/core/theme/app_icons.dart';
import 'dart:async';

import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/features/chat/state/conversation_ui_state.dart';
import 'package:chat_frontend/features/chat/state/sidebar_tab_state.dart';
import 'package:chat_frontend/features/chat/widgets/nav_rail.dart';
import 'package:chat_frontend/features/profile/profile_state.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeMeNotifier extends MeNotifier {
  _FakeMeNotifier(this._user);
  final AppUser _user;

  @override
  FutureOr<AppUser> build() => _user;
}

final _admin = AppUser(
  id: 'u_boss',
  username: 'boss',
  displayName: 'Boss',
  role: UserRole.admin,
);

/// Mỗi route chỉ cần nav rail + một nhãn nhận dạng để test biết đang ở đâu.
Widget _railPage(String label) => Scaffold(
  body: Column(
    children: [
      const SizedBox(width: 300, child: NavRail()),
      Expanded(child: Center(child: Text(label))),
    ],
  ),
);

Future<GoRouter> _pumpNavRail(
  WidgetTester tester, {
  required String initialLocation,
}) async {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/conversations',
        builder: (_, _) => _railPage('màn chào mừng'),
      ),
      GoRoute(
        path: '/chat/:peerId',
        builder: (_, _) => _railPage('khung chat'),
      ),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        meProvider.overrideWith(() => _FakeMeNotifier(_admin)),
        totalUnreadCountProvider.overrideWithValue(0),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

/// Chạy [body] như đang ở bố cục máy tính — nav rail không tồn tại ở giao diện
/// điện thoại, và tab Tin nhắn đánh dấu ở đó mở route toàn màn riêng. Cờ phải
/// được trả về null TRƯỚC khi thân test kết thúc, nên không dùng tearDown.
Future<void> _onDesktop(Future<void> Function() body) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

String _currentPath(GoRouter router) => router.state.uri.path;

void main() {
  group('NavRail giữ hội thoại đang mở', () {
    testWidgets(
      'Đang ở /chat/:peerId, rẽ sang Tin nhắn đánh dấu rồi bấm lại Tin nhắn → vẫn ở khung chat cũ',
      (tester) => _onDesktop(() async {
        // given — đang mở hội thoại u_alice
        final router = await _pumpNavRail(
          tester,
          initialLocation: '/chat/u_alice',
        );

        // when — sang tab Tin nhắn đánh dấu rồi quay lại tab Tin nhắn
        await tester.tap(find.byIcon(AppIcons.bookmarked));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(AppIcons.chatsActive));
        await tester.pumpAndSettle();

        // then — URL không bị thay bằng danh sách, màn chào mừng không hiện
        expect(_currentPath(router), '/chat/u_alice');
        expect(find.text('khung chat'), findsOneWidget);
        expect(find.text('màn chào mừng'), findsNothing);
      }),
    );

    testWidgets(
      'Mở tab Quản lý nhân viên không xoá route hội thoại',
      (tester) => _onDesktop(() async {
        final router = await _pumpNavRail(
          tester,
          initialLocation: '/chat/u_alice',
        );

        await tester.tap(find.byIcon(AppIcons.admin));
        await tester.pumpAndSettle();

        expect(_currentPath(router), '/chat/u_alice');
      }),
    );

    testWidgets(
      'Chưa mở hội thoại nào → bấm Tin nhắn vẫn về danh sách',
      (tester) => _onDesktop(() async {
        final router = await _pumpNavRail(
          tester,
          initialLocation: '/chat/u_alice',
        );

        // given — người dùng đã rời khung chat bằng đường khác
        router.go('/conversations');
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(AppIcons.chatsActive));
        await tester.pumpAndSettle();

        expect(_currentPath(router), '/conversations');
        expect(find.text('màn chào mừng'), findsOneWidget);
      }),
    );

    testWidgets(
      'Bấm Tin nhắn luôn đưa tab sidebar về chat',
      (tester) => _onDesktop(() async {
        await _pumpNavRail(tester, initialLocation: '/chat/u_alice');
        final container = ProviderScope.containerOf(
          tester.element(find.byType(NavRail)),
        );

        await tester.tap(find.byIcon(AppIcons.bookmarked));
        await tester.pumpAndSettle();
        expect(container.read(sidebarTabProvider), SidebarTab.bookmarks);

        await tester.tap(find.byIcon(AppIcons.chatsActive));
        await tester.pumpAndSettle();
        expect(container.read(sidebarTabProvider), SidebarTab.chat);
      }),
    );
  });
}
