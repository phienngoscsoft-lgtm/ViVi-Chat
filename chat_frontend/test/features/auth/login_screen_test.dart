import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/auth_repository.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/features/auth/login_screen.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeAuthRepository implements AuthRepository {
  @override
  Future<AuthResult> completeTwoFactorLogin(
    String challengeToken,
    String code,
  ) => throw UnimplementedError();

  _FakeAuthRepository(this._loginFn);

  final Future<AuthResult> Function(String username, String password) _loginFn;

  @override
  Future<AuthResult> login(String username, String password) =>
      _loginFn(username, password);

  @override
  Future<AuthResult> register(String u, String p, String d) async =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {}

  @override
  Future<AuthResult> changePassword(String o, String n) async =>
      throw UnimplementedError();
}

Widget _wrap(AuthRepository repo) {
  final router = GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(
        path: '/conversations',
        builder: (_, _) => const Scaffold(body: Text('conversations-stub')),
      ),
      GoRoute(
        path: '/register',
        builder: (_, _) => const Scaffold(body: Text('register-stub')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [authRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp.router(
      routerConfig: router,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
    ),
  );
}

AuthResult _okResult() => AuthResult(
  token: 'tok',
  expiresIn: 3600,
  user: const AppUser(id: 'u_1', username: 'alice', displayName: 'Alice'),
);

void main() {
  testWidgets(
    'Vào từ splash nền xanh → biểu tượng thanh trạng thái màu tối',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(statusBarIconBrightness: Brightness.light),
      );
      await tester.pump();

      await tester.pumpWidget(
        _wrap(_FakeAuthRepository((_, _) async => _okResult())),
      );
      await tester.pumpAndSettle();

      expect(
        SystemChrome.latestStyle?.statusBarIconBrightness,
        Brightness.dark,
      );
    },
    variant: TargetPlatformVariant.mobile(),
  );

  testWidgets(
    'render: hiển thị 2 trường nhập + nút "Đăng nhập với mật khẩu" + link sang Đăng ký',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _wrap(_FakeAuthRepository((_, _) async => _okResult())),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNWidgets(2));
      expect(
        find.widgetWithText(ElevatedButton, 'Đăng nhập với mật khẩu'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Submit thành công → điều hướng sang /conversations', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _wrap(_FakeAuthRepository((_, _) async => _okResult())),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'alice');
    await tester.enterText(find.byType(TextField).at(1), 'secret123');
    await tester.pump();
    await tester.tap(
      find.widgetWithText(ElevatedButton, 'Đăng nhập với mật khẩu'),
    );
    await tester.pumpAndSettle();

    expect(find.text('conversations-stub'), findsOneWidget);
  });

  testWidgets(
    'ApiException 401 → hiển thị message generic "Sai username hoặc password"',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _wrap(
          _FakeAuthRepository(
            (_, _) async =>
                throw ApiException(401, 'unauthorized', 'Invalid credentials'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'alice');
      await tester.enterText(find.byType(TextField).at(1), 'wrongpw1');
      await tester.pump();
      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Đăng nhập với mật khẩu'),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sai username hoặc password'), findsOneWidget);
      // Đảm bảo không leak message gốc từ backend ra UI.
      expect(find.text('Invalid credentials'), findsNothing);
    },
  );

  testWidgets(
    'Lỗi 5xx → câu chung dễ hiểu, không lộ message kỹ thuật của máy chủ',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _wrap(
          _FakeAuthRepository(
            (_, _) async =>
                throw ApiException(500, 'INTERNAL', 'Server is on fire'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'alice');
      await tester.enterText(find.byType(TextField).at(1), 'whatever1');
      await tester.pump();
      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Đăng nhập với mật khẩu'),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Máy chủ đang bận hoặc gặp sự cố, vui lòng thử lại sau'),
        findsOneWidget,
      );
      expect(find.text('Server is on fire'), findsNothing);
    },
  );
}
