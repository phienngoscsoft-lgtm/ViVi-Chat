import 'package:chat_frontend/features/auth/register_screen.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

Widget wrap(Widget child) {
  final router = GoRouter(
    initialLocation: '/register',
    routes: [
      GoRoute(path: '/register', builder: (_, _) => child),
      GoRoute(
        path: '/login',
        builder: (_, _) => const Scaffold(body: Text('login')),
      ),
      GoRoute(
        path: '/conversations',
        builder: (_, _) => const Scaffold(body: Text('conversations')),
      ),
    ],
  );
  return ProviderScope(
    child: MaterialApp.router(
      routerConfig: router,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
    ),
  );
}

void main() {
  testWidgets('shows username and password fields plus submit button', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(wrap(const RegisterScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Đăng ký'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(3));
    expect(find.text('Tạo tài khoản'), findsOneWidget);
  });

  testWidgets('client-side validation rejects short username', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(wrap(const RegisterScreen()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'ab');
    await tester.enterText(find.byType(TextFormField).at(1), 'longenoughpw');
    await tester.pump();
    await tester.tap(find.text('Tạo tài khoản'));
    await tester.pump();

    expect(find.textContaining('3-32 ký tự'), findsOneWidget);
  });

  testWidgets('client-side validation rejects short password', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(wrap(const RegisterScreen()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'alice');
    await tester.enterText(find.byType(TextFormField).at(1), '1234');
    await tester.pump();
    await tester.tap(find.text('Tạo tài khoản'));
    await tester.pump();

    expect(find.textContaining('đủ 8 ký tự'), findsOneWidget);
  });

  testWidgets('client-side validation rejects username with invalid chars', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(wrap(const RegisterScreen()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'alice@!');
    await tester.enterText(find.byType(TextFormField).at(1), 'longenoughpw');
    await tester.pump();
    await tester.tap(find.text('Tạo tài khoản'));
    await tester.pump();

    expect(find.textContaining('chữ, số, dấu gạch dưới'), findsOneWidget);
  });
}
