import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/group_hit.dart';
import 'package:chat_frontend/data/models/message_hit.dart';
import 'package:chat_frontend/data/models/message_search_filter.dart';
import 'package:chat_frontend/data/models/search_result.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/search_repository.dart';
import 'package:chat_frontend/features/chat/state/conversations_notifier.dart';
import 'package:chat_frontend/features/global_search/global_search_pane.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stub repository — không gọi HTTP, trả kết quả theo callback do test inject.
class _FakeSearchRepository implements SearchRepository {
  _FakeSearchRepository(this._answer);

  final Future<SearchResult> Function(String q, SearchScope scope) _answer;
  int callCount = 0;
  String? lastQuery;
  SearchScope? lastScope;
  MessageSearchFilter? lastFilter;

  @override
  Future<SearchResult> search(
    String q, {
    SearchScope scope = SearchScope.all,
    MessageSearchFilter filter = MessageSearchFilter.empty,
  }) async {
    callCount++;
    lastQuery = q;
    lastScope = scope;
    lastFilter = filter;
    if (q.trim().isEmpty) return SearchResult.empty;
    return _answer(q, scope);
  }
}

/// Host widget mô phỏng "cột danh sách hội thoại" — render [GlobalSearchPane]
/// trong Scaffold (đúng context production: pane nằm trong scaffold sẵn có).
/// Cờ [_closed] flip khi onClose được gọi, để test khẳng định panel-close
/// behavior mà không cần đo state provider.
class _PaneHost extends StatefulWidget {
  const _PaneHost();
  @override
  State<_PaneHost> createState() => _PaneHostState();
}

class _PaneHostState extends State<_PaneHost> {
  bool _closed = false;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _closed
          ? const Text('pane-closed')
          : GlobalSearchPane(onClose: () => setState(() => _closed = true)),
    );
  }
}

class _StubConversations extends ConversationsNotifier {
  _StubConversations(this._items);

  final List<ConversationSummary> _items;

  @override
  Future<List<ConversationSummary>> build() async => _items;
}

Widget _wrap(
  SearchRepository repo, {
  String? accountId,
  List<ConversationSummary> conversations = const [],
}) {
  final router = GoRouter(
    initialLocation: '/host',
    routes: [
      GoRoute(path: '/host', builder: (_, _) => const _PaneHost()),
      GoRoute(
        path: '/chat/:peerId',
        builder: (_, state) =>
            Scaffold(body: Text('chat-stub-${state.pathParameters['peerId']}')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      searchRepositoryProvider.overrideWithValue(repo),
      conversationsProvider.overrideWith(
        () => _StubConversations(conversations),
      ),
      if (accountId != null)
        currentAccountIdProvider.overrideWithValue(accountId),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
    ),
  );
}

SearchResult _resultWith({
  String query = 'dân',
  List<UserSummary> contacts = const [],
  List<MessageHit> messages = const [],
}) {
  return SearchResult(query: query, contacts: contacts, messages: messages);
}

UserSummary _user(String id, String username, String display) =>
    UserSummary(id: id, username: username, displayName: display);

MessageHit _hit({
  required String id,
  required String text,
  required UserSummary peer,
  required bool senderIsMe,
  int tsOffsetMs = 0,
}) {
  return MessageHit(
    messageId: id,
    conversationId: 'c_${peer.id}',
    peer: peer,
    senderId: senderIsMe ? 'u_me' : peer.id,
    senderDisplayName: senderIsMe ? 'Me' : peer.displayName,
    senderIsMe: senderIsMe,
    snippet: text,
    ts: DateTime.now().millisecondsSinceEpoch - tsOffsetMs,
  );
}

void main() {
  testWidgets('Khởi đầu — render 4 tab + search bar + state initial', (
    tester,
  ) async {
    final repo = _FakeSearchRepository((q, s) async => _resultWith(query: q));
    await tester.pumpWidget(_wrap(repo));
    await tester.pumpAndSettle();

    expect(find.text('Tất cả'), findsOneWidget);
    expect(find.text('Liên hệ'), findsOneWidget);
    expect(find.text('Tin nhắn'), findsOneWidget);
    expect(find.text('File'), findsOneWidget);
    expect(find.text('Đóng'), findsOneWidget);
    expect(
      find.text('Nhập từ khóa để tìm kiếm liên hệ, tin nhắn'),
      findsOneWidget,
    );
    expect(repo.callCount, 0); // chưa có query → không gọi API
  });

  testWidgets(
    'Gõ query → sau debounce render section Liên hệ + Tin nhắn với highlight',
    (tester) async {
      final khang = _user('u_khang', 'khang', 'Khang Dân');
      final repo = _FakeSearchRepository(
        (q, s) async => _resultWith(
          query: q,
          contacts: [khang],
          messages: [
            _hit(
              id: 'm1',
              text: 'Bạn: Nãy xem rồi mà quên ko nhắn lại',
              peer: khang,
              senderIsMe: true,
            ),
          ],
        ),
      );

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'dân');
      // Vượt debounce 300ms
      await tester.pump(const Duration(milliseconds: 320));
      await tester.pumpAndSettle();

      expect(repo.callCount, 1);
      expect(repo.lastQuery, 'dân');
      expect(repo.lastScope, SearchScope.all);

      expect(find.text('Liên hệ (1)'), findsOneWidget);
      expect(find.text('Tin nhắn (1)'), findsOneWidget);
      expect(find.text('Xem tất cả tin nhắn'), findsOneWidget);
      // Tên peer xuất hiện 2 lần: 1 trong section Liên hệ (tile contact),
      // 1 trong section Tin nhắn (dòng tên peer của message tile).
      expect(find.text('Khang Dân'), findsNWidgets(2));
    },
  );

  testWidgets(
    'Bấm "Xem tất cả tin nhắn" → chuyển sang tab Tin nhắn và gọi scope messages',
    (tester) async {
      final khang = _user('u_khang', 'khang', 'Khang Dân');
      final repo = _FakeSearchRepository(
        (q, s) async => _resultWith(
          query: q,
          contacts: s == SearchScope.messages ? const [] : [khang],
          messages: [
            _hit(
              id: 'm1',
              text: 'Bạn: ok dân nhé',
              peer: khang,
              senderIsMe: true,
            ),
          ],
        ),
      );

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'dân');
      await tester.pump(const Duration(milliseconds: 320));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Xem tất cả tin nhắn'));
      await tester.pumpAndSettle();

      // 1 lần all + 1 lần messages
      expect(repo.callCount, 2);
      expect(repo.lastScope, SearchScope.messages);
      // Bar filter chỉ xuất hiện ở tab Tin nhắn
      expect(find.text('Lọc theo:'), findsOneWidget);
      expect(find.text('Người gửi'), findsOneWidget);
      expect(find.text('Ngày gửi'), findsOneWidget);
    },
  );

  testWidgets('Bấm nút clear → reset state về initial + huỷ kết quả hiện tại', (
    tester,
  ) async {
    final repo = _FakeSearchRepository(
      (q, s) async =>
          _resultWith(query: q, contacts: [_user('u1', 'foo', 'Foo Bar')]),
    );
    await tester.pumpWidget(_wrap(repo));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'foo');
    await tester.pump(const Duration(milliseconds: 320));
    await tester.pumpAndSettle();
    expect(find.text('Foo Bar'), findsOneWidget);

    // Suffix icon clear xuất hiện khi input có text
    await tester.tap(find.byTooltip('Xóa'));
    await tester.pumpAndSettle();

    expect(find.text('Foo Bar'), findsNothing);
    expect(
      find.text('Nhập từ khóa để tìm kiếm liên hệ, tin nhắn'),
      findsOneWidget,
    );
  });

  testWidgets('Tab File → empty state + filter bar Loại/Ngày gửi', (
    tester,
  ) async {
    final repo = _FakeSearchRepository((q, s) async => _resultWith(query: q));
    await tester.pumpWidget(_wrap(repo));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'foo');
    await tester.pump(const Duration(milliseconds: 320));
    await tester.pumpAndSettle();

    await tester.tap(find.text('File'));
    await tester.pumpAndSettle();

    expect(find.text('Loại'), findsOneWidget);
    expect(find.text('Ngày gửi'), findsOneWidget);
    expect(find.text('Không tìm thấy kết quả'), findsOneWidget);
  });

  testWidgets(
    'Tap message hit → đóng panel (onClose) rồi điều hướng /chat/:peerId',
    (tester) async {
      final khang = _user('u_khang', 'khang', 'Khang Dân');
      final repo = _FakeSearchRepository(
        (q, s) async => _resultWith(
          query: q,
          messages: [
            _hit(id: 'm1', text: 'Bạn: dân ơi', peer: khang, senderIsMe: true),
          ],
        ),
      );
      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'dân');
      await tester.pump(const Duration(milliseconds: 320));
      await tester.pumpAndSettle();

      // Tap dòng preview tin nhắn (text có prefix "Bạn: ")
      await tester.tap(find.textContaining('dân ơi').first);
      await tester.pumpAndSettle();

      expect(find.text('chat-stub-u_khang'), findsOneWidget);
    },
  );

  testWidgets('Bấm "Đóng" → onClose chạy, host hiện "pane-closed"', (
    tester,
  ) async {
    final repo = _FakeSearchRepository((q, s) async => _resultWith(query: q));
    await tester.pumpWidget(_wrap(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();

    expect(find.text('pane-closed'), findsOneWidget);
    expect(find.text('Tất cả'), findsNothing);
  });

  testWidgets('Tap contact hit → onClose chạy + điều hướng /chat/:peerId', (
    tester,
  ) async {
    final khang = _user('u_khang', 'khang', 'Khang Dân');
    final repo = _FakeSearchRepository(
      (q, s) async => _resultWith(query: q, contacts: [khang]),
    );
    await tester.pumpWidget(_wrap(repo));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'dân');
    await tester.pump(const Duration(milliseconds: 320));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Khang Dân').first);
    await tester.pumpAndSettle();

    // Khi route đã đổi sang /chat → pane host bị unmount, chỉ còn chat stub.
    expect(find.text('chat-stub-u_khang'), findsOneWidget);
  });

  testWidgets(
    'Tab Tin nhắn → chọn preset "7 ngày qua" → gọi lại API với from/to',
    (tester) async {
      final repo = _FakeSearchRepository((q, s) async => _resultWith(query: q));
      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      // Đến tab Tin nhắn để filter bar hiện ra
      await tester.tap(find.text('Tin nhắn'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'kw');
      await tester.pump(const Duration(milliseconds: 320));
      await tester.pumpAndSettle();
      final callsBefore = repo.callCount;

      await tester.tap(find.text('Ngày gửi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('7 ngày qua'));
      await tester.pumpAndSettle();

      // Sau khi pick preset → dialog đóng, controller refetch messages
      expect(repo.callCount, callsBefore + 1);
      expect(repo.lastScope, SearchScope.messages);
      expect(repo.lastFilter?.from, isNotNull);
      expect(repo.lastFilter?.to, isNotNull);

      // Chip đổi nhãn → label "Ngày gửi" gốc không còn, hiển thị khoảng dd/MM - dd/MM
      expect(find.text('Ngày gửi'), findsNothing);
    },
  );

  group('Tìm gần đây', () {
    final mai = _user('u_mai', 'mai', 'Mai Anh');
    const projectRoom = GroupHit(
      id: 'room_1',
      name: 'Nhóm dự án',
      memberCount: 5,
    );
    late _FakeSearchRepository repo;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      repo = _FakeSearchRepository(
        (q, s) async => SearchResult(
          query: q,
          contacts: [mai],
          groups: const [projectRoom],
          messages: [
            _hit(id: 'm1', text: 'nội dung tin', peer: mai, senderIsMe: false),
          ],
        ),
      );
    });

    // Bỏ hẳn cây widget cũ để giống mở lại panel từ đầu; dữ liệu còn lại là
    // phần đã lưu xuống máy.
    Future<void> openPane(
      WidgetTester tester, {
      List<ConversationSummary> conversations = const [],
    }) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        _wrap(repo, accountId: 'alice', conversations: conversations),
      );
      await tester.pumpAndSettle();
    }

    Future<void> search(WidgetTester tester) async {
      await tester.enterText(find.byType(TextField), 'a');
      await tester.pump(const Duration(milliseconds: 320));
      await tester.pumpAndSettle();
    }

    Future<void> searchAndOpen(WidgetTester tester, String name) async {
      await openPane(tester);
      await search(tester);
      await tester.tap(find.text(name).first);
      await tester.pumpAndSettle();
    }

    Finder recentEntry(String chatKey) =>
        find.byKey(ValueKey('recent_search_$chatKey'));

    testWidgets('Mở một người rồi một nhóm → cả hai hiện, nhóm đứng trên', (
      tester,
    ) async {
      await searchAndOpen(tester, 'Mai Anh');
      await searchAndOpen(tester, 'Nhóm dự án');
      await openPane(tester);

      expect(find.text('Tìm gần đây'), findsOneWidget);
      expect(
        tester.getTopLeft(recentEntry('room_1')).dy,
        lessThan(tester.getTopLeft(recentEntry('u_mai')).dy),
      );
    });

    testWidgets('Bấm một người trong danh sách → vào thẳng đoạn chat', (
      tester,
    ) async {
      await searchAndOpen(tester, 'Mai Anh');
      await openPane(tester);
      final callsBefore = repo.callCount;

      await tester.tap(recentEntry('u_mai'));
      await tester.pumpAndSettle();

      expect(find.text('chat-stub-u_mai'), findsOneWidget);
      expect(repo.callCount, callsBefore);
    });

    testWidgets('Chỉ gõ tìm mà không mở ai → không lưu gì', (tester) async {
      await openPane(tester);
      await search(tester);
      await tester.tap(find.byTooltip('Xóa'));
      await tester.pumpAndSettle();

      expect(find.text('Tìm gần đây'), findsNothing);
    });

    testWidgets(
      'Rê chuột vào một mục rồi bấm X → mục đó biến mất',
      (tester) async {
        await searchAndOpen(tester, 'Mai Anh');
        await searchAndOpen(tester, 'Nhóm dự án');
        await openPane(tester);

        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        await mouse.moveTo(tester.getCenter(recentEntry('u_mai')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: recentEntry('u_mai'),
            matching: find.byIcon(Icons.close),
          ),
        );
        await tester.pumpAndSettle();

        expect(recentEntry('u_mai'), findsNothing);
        expect(recentEntry('room_1'), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets('Hội thoại bị ẩn sau đó → không hiện trong danh sách', (
      tester,
    ) async {
      await searchAndOpen(tester, 'Mai Anh');
      await searchAndOpen(tester, 'Nhóm dự án');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('hidden_conversations_alice', ['c_mai']);

      await openPane(tester, conversations: [_dmWith(mai)]);

      expect(recentEntry('u_mai'), findsNothing);
      expect(recentEntry('room_1'), findsOneWidget);
    });

    testWidgets('Người đó đổi tên → hiện tên mới theo danh sách hội thoại', (
      tester,
    ) async {
      await searchAndOpen(tester, 'Mai Anh');
      await openPane(
        tester,
        conversations: [_dmWith(_user('u_mai', 'mai', 'Mai Anh Trần'))],
      );

      expect(find.text('Mai Anh Trần'), findsOneWidget);
      expect(find.text('Mai Anh'), findsNothing);
    });
  });
}

ConversationSummary _dmWith(UserSummary peer) => ConversationSummary(
  conversationId: 'c_mai',
  peer: peer,
  lastMessage: const LastMessagePreview(
    id: 'm1',
    text: '',
    ts: 0,
    senderIsMe: false,
  ),
);
