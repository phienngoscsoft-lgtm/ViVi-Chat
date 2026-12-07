import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/user_repository.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/features/user_search/user_search_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeUserRepository implements UserRepository {
  _FakeUserRepository(this._fn);
  final Future<List<UserSummary>> Function(String q) _fn;

  @override
  Future<List<UserSummary>> search(String q) => _fn(q);

  @override
  Future<AppUser> fetchUserProfile(String userId) async =>
      throw UnimplementedError();
}

Widget _wrap(UserRepository repo) {
  final router = GoRouter(
    initialLocation: '/search',
    routes: [
      GoRoute(path: '/search', builder: (_, _) => const UserSearchScreen()),
      GoRoute(
        path: '/chat/:peerId',
        builder: (_, state) =>
            Scaffold(body: Text('chat-stub-${state.pathParameters['peerId']}')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [userRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp.router(
      routerConfig: router,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
    ),
  );
}

void main() {
  const bob = UserSummary(
    id: 'u_bob',
    username: 'bob',
    displayName: 'Bob Trần',
  );
  const carol = UserSummary(
    id: 'u_carol',
    username: 'carol',
    displayName: 'Carol Lê',
  );

  testWidgets('render ban đầu → hiển thị empty-state "Nhập từ khoá..."', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_FakeUserRepository((_) async => [])));
    await tester.pumpAndSettle();

    expect(find.text('Nhập từ khoá để bắt đầu tìm'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets(
    'Gõ "bob" + debounce 300ms → mock repo trả Bob → render list 1 item',
    (tester) async {
      await tester.pumpWidget(
        _wrap(_FakeUserRepository((q) async => q == 'bob' ? [bob] : [])),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'bob');
      // chờ qua debounce + future
      await tester.pump(const Duration(milliseconds: 310));
      await tester.pumpAndSettle();

      expect(find.text('Bob Trần'), findsOneWidget);
      expect(find.text('@bob'), findsOneWidget);
    },
  );

  testWidgets('Kết quả rỗng → hiển thị "Không tìm thấy ai khớp với \'xyz\'"', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_FakeUserRepository((_) async => const [])));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'xyz');
    await tester.pump(const Duration(milliseconds: 310));
    await tester.pumpAndSettle();

    expect(find.text("Không tìm thấy ai khớp với 'xyz'"), findsOneWidget);
  });

  testWidgets('Tap vào kết quả → điều hướng /chat/:peerId', (tester) async {
    await tester.pumpWidget(_wrap(_FakeUserRepository((_) async => [bob])));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'bob');
    await tester.pump(const Duration(milliseconds: 310));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bob Trần'));
    await tester.pumpAndSettle();

    expect(find.text('chat-stub-u_bob'), findsOneWidget);
  });

  testWidgets(
    'Gõ liên tục thay thế kết quả — chỉ response của lần gõ cuối hiển thị',
    (tester) async {
      // Giả lập response chậm cho 'bo' (200ms) và nhanh cho 'carol' (10ms).
      Future<List<UserSummary>> fakeSearch(String q) async {
        if (q == 'bo') {
          await Future<void>.delayed(const Duration(milliseconds: 200));
          return [bob];
        }
        if (q == 'carol') {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return [carol];
        }
        return const [];
      }

      await tester.pumpWidget(_wrap(_FakeUserRepository(fakeSearch)));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'bo');
      // Đợi qua debounce → lần search 'bo' bắt đầu (chậm 200ms)
      await tester.pump(const Duration(milliseconds: 310));

      // Trong lúc 'bo' chưa response, user gõ tiếp 'carol'
      await tester.enterText(find.byType(TextField), 'carol');
      await tester.pump(const Duration(milliseconds: 310));

      // Đợi cả 2 response hoàn tất
      await tester.pumpAndSettle();

      // Kết quả cuối cùng phải là 'carol', không phải 'bo'
      expect(find.text('Carol Lê'), findsOneWidget);
      expect(find.text('Bob Trần'), findsNothing);
    },
  );

  testWidgets('Xoá hết text → quay về empty-state', (tester) async {
    await tester.pumpWidget(_wrap(_FakeUserRepository((_) async => [bob])));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'bob');
    await tester.pump(const Duration(milliseconds: 310));
    await tester.pumpAndSettle();
    expect(find.text('Bob Trần'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump(const Duration(milliseconds: 310));
    await tester.pumpAndSettle();

    expect(find.text('Nhập từ khoá để bắt đầu tìm'), findsOneWidget);
    expect(find.text('Bob Trần'), findsNothing);
  });
}
