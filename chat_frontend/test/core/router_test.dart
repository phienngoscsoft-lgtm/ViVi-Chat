import 'package:chat_frontend/core/router.dart';
import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeAuthStorage implements AuthStorage {
  _FakeAuthStorage({this.token});

  String? token;
  String? userId;
  String? username;
  String? refreshToken;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<String?> readUserId() async => userId;

  @override
  String? get currentUserId => userId;

  @override
  bool get isSessionLoaded => true;

  @override
  String? get currentToken => token;

  @override
  Future<void> ensureSessionLoaded() async {}

  @override
  Future<String?> readUsername() async => username;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> save({
    required String token,
    required String userId,
    required String username,
    String? refreshToken,
  }) async {
    this.token = token;
    this.userId = userId;
    this.username = username;
    this.refreshToken = refreshToken;
  }

  @override
  Future<void> clear() async {
    token = null;
    userId = null;
    username = null;
    refreshToken = null;
  }
}

class _FakeApiClient implements ApiClient {
  @override
  Future<bool> refreshSession() async => false;

  _FakeApiClient(this._getHandler);

  final Future<dynamic> Function(String path) _getHandler;

  @override
  Future<dynamic> get(String path) => _getHandler(path);

  @override
  Future<dynamic> post(String path, {Object? body, bool auth = true}) async =>
      null;

  @override
  Future<dynamic> put(String path, {Object? body, bool auth = true}) async =>
      null;

  @override
  Future<dynamic> delete(String path, {Object? body, bool auth = true}) async =>
      null;

  @override
  Future<dynamic> postMultipart(
    String path,
    List<int> bytes, {
    required String filename,
    String fileField = 'file',
  }) async => null;

  @override
  Future<T> rotateCredentials<T>(Future<T> Function() rotate) => rotate();
}

ProviderContainer _container({
  required AuthStorage storage,
  required ApiClient api,
}) {
  return ProviderContainer(
    overrides: [
      authStorageProvider.overrideWithValue(storage),
      apiClientProvider.overrideWithValue(api),
    ],
  );
}

Future<void> _pumpRouter(
  WidgetTester tester,
  ProviderContainer container,
) async {
  final router = container.read(routerProvider);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Splash + không có token → điều hướng /login', (tester) async {
    final container = _container(
      storage: _FakeAuthStorage(),
      api: _FakeApiClient((_) async => null),
    );
    addTearDown(container.dispose);

    await _pumpRouter(tester, container);

    final router = container.read(routerProvider);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/login');
  });

  testWidgets('Splash + token hợp lệ + /api/me OK → /conversations', (
    tester,
  ) async {
    final container = _container(
      storage: _FakeAuthStorage(token: 'tok123'),
      api: _FakeApiClient((path) async {
        expect(path, '/api/me');
        return {'id': 'u_1', 'username': 'alice', 'displayName': 'Alice'};
      }),
    );
    addTearDown(container.dispose);

    await _pumpRouter(tester, container);

    final router = container.read(routerProvider);
    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      '/conversations',
    );
  });

  testWidgets('Splash + token nhưng /api/me trả 401 → /login (token đã clear)', (
    tester,
  ) async {
    final storage = _FakeAuthStorage(token: 'expired');
    final container = _container(
      storage: storage,
      api: _FakeApiClient((_) async {
        // Mô phỏng ApiClient đã clear storage trước khi throw, giống production.
        await storage.clear();
        throw ApiException(401, 'unauthorized', 'Token hết hạn');
      }),
    );
    addTearDown(container.dispose);

    await _pumpRouter(tester, container);

    final router = container.read(routerProvider);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/login');
    expect(storage.token, isNull, reason: 'token phải bị clear sau 401');
  });

  // Gốc lỗi "phải bấm hai lần mới vào được hội thoại": redirect async mở ra một
  // khoảng chờ giữa lúc gọi `go` và lúc route mới được áp; chỉ cần một thông báo
  // khác của router rơi vào khoảng đó là lượt điều hướng bị huỷ và URL cũ được
  // áp lại. Redirect đồng bộ đóng hẳn khoảng chờ ấy.
  testWidgets(
    'Phiên đã nằm trong RAM → go(/chat/:peerId) áp URL ngay, không cần chờ khung hình sau',
    (tester) async {
      // given — đã đăng nhập và đang đứng ở danh sách hội thoại
      final container = _container(
        storage: _FakeAuthStorage(token: 'tok123'),
        api: _FakeApiClient(
          (_) async => {
            'id': 'u_1',
            'username': 'alice',
            'displayName': 'Alice',
          },
        ),
      );
      addTearDown(container.dispose);
      await _pumpRouter(tester, container);
      final router = container.read(routerProvider);
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/conversations',
      );

      // when — bấm vào một hội thoại
      router.go('/chat/u_2');

      // then — URL đổi NGAY, chưa qua bất kỳ `pump` nào
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/chat/u_2',
        reason:
            'redirect còn async thì lượt điều hướng này có thể bị huỷ giữa '
            'chừng và người dùng phải bấm lần thứ hai',
      );
    },
  );

  // Điều phối cold start từ nút "Nghe": SplashScreen và luồng accept-from-push
  // chạy đua cùng mở `/call`. `pushCallScreenOnce` là chốt chống đẩy trùng.
  group('pushCallScreenOnce', () {
    Future<GoRouter> pumpTwoRouteApp(WidgetTester tester) async {
      final router = GoRouter(
        initialLocation: '/conversations',
        routes: [
          GoRoute(
            path: '/conversations',
            builder: (_, _) => const Scaffold(body: Text('conversations')),
          ),
          GoRoute(
            path: '/call',
            builder: (_, _) => const Scaffold(body: Text('call')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('đang ở /conversations → đẩy sang /call', (tester) async {
      // given — app đang ở danh sách hội thoại
      final router = await pumpTwoRouteApp(tester);

      // when
      pushCallScreenOnce(router);
      await tester.pumpAndSettle();

      // then
      expect(router.state.uri.path, '/call');
    });

    testWidgets('gọi 2 lần khi đã ở /call → chỉ một frame /call trên stack', (
      tester,
    ) async {
      // given — đã điều hướng vào màn gọi (mô phỏng luồng accept đẩy trước)
      final router = await pumpTwoRouteApp(tester);
      pushCallScreenOnce(router);
      await tester.pumpAndSettle();

      // when — luồng thứ hai (splash) gọi lại lúc đã đứng ở /call
      pushCallScreenOnce(router);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/call');

      // then — pop MỘT lần phải về /conversations: chứng minh không đẩy trùng
      router.pop();
      await tester.pumpAndSettle();
      expect(
        router.state.uri.path,
        '/conversations',
        reason: 'chỉ được có đúng một frame /call, pop 1 lần là về gốc',
      );
    });

    testWidgets(
      'cold-start còn splash `/` dưới đáy → pop /call KHÔNG lộ splash',
      (tester) async {
        // given — app cold-start từ nút "Nghe": stack ban đầu chỉ có splash `/`
        final router = GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const Scaffold(body: Text('splash')),
            ),
            GoRoute(
              path: '/conversations',
              builder: (_, _) => const Scaffold(body: Text('conversations')),
            ),
            GoRoute(
              path: '/call',
              builder: (_, _) => const Scaffold(body: Text('call')),
            ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(MaterialApp.router(routerConfig: router));
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/');

        // when — luồng accept-from-push mở màn gọi
        pushCallScreenOnce(router);
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/call');

        // then — kết thúc gọi (pop /call) phải lộ /conversations, KHÔNG phải
        // splash loading vĩnh viễn
        router.pop();
        await tester.pumpAndSettle();
        expect(
          router.state.uri.path,
          '/conversations',
          reason:
              'splash `/` phải bị thay bằng /conversations trước khi đẩy /call',
        );
      },
    );
  });

  // Cold start từ share sheet Android: splash `go('/conversations')` rồi mở
  // ngay màn chia sẻ. Router thật có redirect async (đọc token) nên `go` chưa
  // áp xong khi `push` chạy — trước đây stack thành [splash, share] và gửi
  // xong pop về màn trắng quay vòng mãi.
  group('pushAboveMainScreen', () {
    Future<GoRouter> pumpSplashAppWithAsyncRedirect(WidgetTester tester) async {
      final router = GoRouter(
        initialLocation: '/',
        redirect: (_, state) async {
          await Future<void>.delayed(Duration.zero);
          return null;
        },
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('splash')),
          ),
          GoRoute(
            path: '/conversations',
            builder: (_, _) => const Scaffold(body: Text('conversations')),
          ),
          GoRoute(
            path: '/share-receiver',
            builder: (_, _) => const Scaffold(body: Text('share')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets(
      'splash vừa go(/conversations) rồi mở màn chia sẻ → pop về danh sách hội thoại, không kẹt splash',
      (tester) async {
        // given — app cold start, đang ở splash
        final router = await pumpSplashAppWithAsyncRedirect(tester);
        expect(router.state.uri.path, '/');

        // when — y hệt SplashScreen: go rồi mở màn chia sẻ liền sau
        router.go('/conversations');
        pushAboveMainScreen(router, '/share-receiver');
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/share-receiver');

        // then — gửi xong đóng màn chia sẻ
        router.pop();
        await tester.pumpAndSettle();
        expect(
          router.state.uri.path,
          '/conversations',
          reason: 'splash không được nằm dưới màn chia sẻ',
        );
        expect(find.text('splash'), findsNothing);
      },
    );

    testWidgets('đang ở màn chính → đẩy thẳng, pop về đúng chỗ cũ', (
      tester,
    ) async {
      // given
      final router = await pumpSplashAppWithAsyncRedirect(tester);
      router.go('/conversations');
      await tester.pumpAndSettle();

      // when
      pushAboveMainScreen(router, '/share-receiver');
      await tester.pumpAndSettle();
      router.pop();
      await tester.pumpAndSettle();

      // then
      expect(router.state.uri.path, '/conversations');
    });
  });

  // Tap thông báo lúc app bị killed: luồng push mở hội thoại chạy khi splash
  // còn đợi /api/me; splash xong mới go(/conversations) và xoá mất lệnh push.
  group('pushAfterSplashSettles', () {
    Future<GoRouter> pumpSplashApp(WidgetTester tester) async {
      final router = GoRouter(
        initialLocation: '/',
        redirect: (_, state) async {
          await Future<void>.delayed(Duration.zero);
          return null;
        },
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('splash')),
          ),
          GoRoute(
            path: '/login',
            builder: (_, _) => const Scaffold(body: Text('login')),
          ),
          GoRoute(
            path: '/conversations',
            builder: (_, _) => const Scaffold(body: Text('conversations')),
          ),
          GoRoute(
            path: '/chat/:peerId',
            builder: (_, _) => const Scaffold(body: Text('chat')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets(
      'Tap thông báo khi mở lạnh, splash vào màn chính sau → mở đúng hội thoại, back về danh sách',
      (tester) async {
        // given — đang ở splash, lệnh mở hội thoại tới trước
        final router = await pumpSplashApp(tester);
        pushAfterSplashSettles(router, '/chat/u_peer');
        await tester.pumpAndSettle();
        expect(
          router.state.uri.path,
          '/',
          reason: 'chưa được đẩy khi còn splash',
        );

        // when — splash xác thực xong
        router.go('/conversations');
        await tester.pumpAndSettle();

        // then
        expect(router.state.uri.path, '/chat/u_peer');
        router.pop();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/conversations');
      },
    );

    testWidgets('Splash chuyển sang đăng nhập → không mở hội thoại', (
      tester,
    ) async {
      // given
      final router = await pumpSplashApp(tester);
      pushAfterSplashSettles(router, '/chat/u_peer');

      // when
      router.go('/login');
      await tester.pumpAndSettle();

      // then
      expect(router.state.uri.path, '/login');
    });

    testWidgets('App đang ở màn chính → đẩy thẳng hội thoại', (tester) async {
      // given
      final router = await pumpSplashApp(tester);
      router.go('/conversations');
      await tester.pumpAndSettle();

      // when
      pushAfterSplashSettles(router, '/chat/u_peer');
      await tester.pumpAndSettle();

      // then
      expect(router.state.uri.path, '/chat/u_peer');
    });
  });
}
