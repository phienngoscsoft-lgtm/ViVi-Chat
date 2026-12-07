import 'package:chat_frontend/data/user_repository.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/features/chat/widgets/add_conversation_modal.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _FakeUserRepository implements UserRepository {
  _FakeUserRepository(this.searchResults);
  final List<UserSummary> searchResults;

  @override
  Future<List<UserSummary>> search(String q) async => searchResults;

  @override
  Future<AppUser> fetchUserProfile(String userId) async =>
      throw UnimplementedError();
}

class TestHomeScreen extends StatelessWidget {
  const TestHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ElevatedButton(
        onPressed: () => AddConversationModal.show(context),
        child: const Text('Mở modal'),
      ),
    );
  }
}

Widget _wrap({required UserRepository userRepo}) {
  final testRouter = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (context, _) => const TestHomeScreen()),
      GoRoute(
        path: '/chat/:peerId',
        builder: (context, state) =>
            Scaffold(body: Text('chat-stub-${state.pathParameters['peerId']}')),
      ),
    ],
  );

  return ProviderScope(
    overrides: [userRepositoryProvider.overrideWithValue(userRepo)],
    child: MaterialApp.router(
      routerConfig: testRouter,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
    ),
  );
}

void main() {
  const carol = UserSummary(
    id: 'u_carol',
    username: 'carol',
    displayName: 'Carol Lê',
  );

  testWidgets(
    'AddConversationModal renders correctly and shows search instruction',
    (tester) async {
      final userRepo = _FakeUserRepository([]);

      await tester.pumpWidget(_wrap(userRepo: userRepo));
      await tester.pumpAndSettle();

      // Open the modal
      await tester.tap(find.text('Mở modal'));
      await tester.pumpAndSettle();

      expect(find.text('Thêm cuộc trò chuyện'), findsOneWidget);
      expect(find.text('🇻🇳 (+84)'), findsOneWidget);
      expect(
        find.text('Nhập số điện thoại hoặc Username để tìm kiếm đồng nghiệp.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Searching username displays correct result and allows messaging',
    (tester) async {
      final userRepo = _FakeUserRepository([carol]);

      await tester.pumpWidget(_wrap(userRepo: userRepo));
      await tester.pumpAndSettle();

      // Open the modal
      await tester.tap(find.text('Mở modal'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'carol');
      await tester.tap(find.text('Tìm kiếm'));
      await tester.pumpAndSettle();

      expect(find.text('Kết quả tìm kiếm'), findsOneWidget);
      expect(find.text('Carol Lê'), findsOneWidget);
      expect(find.text('@carol'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Nhắn tin'), findsOneWidget);

      await tester.tap(find.widgetWithText(ElevatedButton, 'Nhắn tin'));
      await tester.pumpAndSettle();

      expect(find.text('chat-stub-u_carol'), findsOneWidget);
    },
  );
}
