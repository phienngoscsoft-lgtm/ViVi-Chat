import 'package:chat_frontend/data/bookmark_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/models/bookmark_entry.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/forward_request.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/bookmarks/bookmarks_screen.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/feature013_chat_repo_stubs.dart';

/// Widget test cho US5 — BookmarksScreen "Tin nhắn quan trọng".
class _FakeChatRepo
    with Feature013ChatRepoStubs
    implements BookmarkRepository, MessageRepository {
  _FakeChatRepo(this._page, {BookmarkListPage? nextPage})
    : _nextPage = nextPage;
  final BookmarkListPage _page;

  /// Trang trả về khi có cursor `before` — dùng cho test tải-thêm.
  final BookmarkListPage? _nextPage;

  /// (messageId, bookmarked) của mỗi lần gọi setBookmark.
  final List<(String, bool)> setBookmarkCalls = [];

  @override
  Future<BookmarkListPage> listBookmarks({int? limit, int? before}) async =>
      before == null
      ? _page
      : (_nextPage ?? const BookmarkListPage(items: [], hasMore: false));

  // Stubs khác.
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  @override
  Future<BookmarkState> setBookmark(String messageId, bool bookmarked) async {
    setBookmarkCalls.add((messageId, bookmarked));
    return BookmarkState(messageId: messageId, bookmarked: bookmarked);
  }

  @override
  Future<List<ConversationSummary>> listConversations() async =>
      throw UnimplementedError();
  @override
  Future<DmHistoryPage> historyDm(
    String peerId, {
    int? limit,
    String? before,
    String? until,
  }) async => const DmHistoryPage(items: [], nextBefore: null, hasMore: false);
  @override
  Future<ChatMessage> sendDm(
    String peerId,
    String text, {
    String? clientId,
    String? replyToMessageId,
    Attachment? attachment,
    String? stickerId,
    ContactRef? contact,
    LocationRef? location,
    MessageTextFormat? format,
  }) async => throw UnimplementedError();
  @override
  Future<List<MessageReaction>> setReaction(
    String messageId,
    String? emoji,
  ) async => throw UnimplementedError();
  @override
  Future<PinState> setPin(String messageId, bool pinned) async =>
      throw UnimplementedError();
  @override
  Future<List<PinnedMessage>> listPinsDm(String peerId) async => const [];
  @override
  Future<RecallResult> recallMessage(String messageId) async =>
      throw UnimplementedError();
  @override
  Future<void> hideForMe(String messageId, {required String? chatId}) async =>
      throw UnimplementedError();
  @override
  Future<int> hideForMeBatch(
    List<String> ids, {
    required String? chatId,
  }) async => throw UnimplementedError();
  @override
  Future<ForwardResponse> forward(ForwardRequest request) async =>
      throw UnimplementedError();
}

void main() {
  ChatMessage bookmarkedMessage(
    String id,
    String text, {
    bool isRecalled = false,
  }) => ChatMessage(
    id: id,
    from: 'u_bob',
    to: 'u_alice',
    text: text,
    ts: DateTime.now().millisecondsSinceEpoch,
    isBookmarked: true,
    isRecalled: isRecalled,
  );

  BookmarkEntry entry(
    ChatMessage m,
    String peerDisplay, {
    int? offsetMinutes,
  }) => BookmarkEntry(
    message: m,
    originDm: OriginDmInfo(
      conversationId: 'c_${m.from}',
      peer: BookmarkPeer(
        id: 'u_bob',
        username: 'bob',
        displayName: peerDisplay,
      ),
    ),
    bookmarkedAt: DateTime.now()
        .subtract(Duration(minutes: offsetMinutes ?? 0))
        .millisecondsSinceEpoch,
    sender: BookmarkPeer(
      id: 'u_bob',
      username: 'bob',
      displayName: peerDisplay,
    ),
  );

  Widget wrap(BookmarkRepository repo) {
    final router = GoRouter(
      initialLocation: '/bookmarks',
      routes: [
        GoRoute(path: '/bookmarks', builder: (_, _) => const BookmarksScreen()),
        // Stub route /chat/:peerId để test tap-to-navigate không crash.
        GoRoute(
          path: '/chat/:peerId',
          builder: (_, _) => const Scaffold(body: Text('chat-stub')),
        ),
      ],
    );
    return ProviderScope(
      overrides: [bookmarkRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
      ),
    );
  }

  testWidgets('Empty → hiển thị state rỗng với hướng dẫn', (tester) async {
    await tester.pumpWidget(
      wrap(_FakeChatRepo(const BookmarkListPage(items: [], hasMore: false))),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Chưa có tin nhắn quan trọng'), findsOneWidget);
  });

  testWidgets(
    '3 bookmark → render list với displayName + preview + relative time',
    (tester) async {
      final page = BookmarkListPage(
        items: [
          entry(bookmarkedMessage('m_1', 'địa chỉ shop X'), 'Bob Nguyễn'),
          entry(
            bookmarkedMessage('m_2', 'mã OTP 123456'),
            'Bob Nguyễn',
            offsetMinutes: 5,
          ),
          entry(
            bookmarkedMessage('m_3', 'tin đã thu hồi', isRecalled: true),
            'Bob Nguyễn',
            offsetMinutes: 30,
          ),
        ],
        hasMore: false,
      );
      await tester.pumpWidget(wrap(_FakeChatRepo(page)));
      await tester.pumpAndSettle();

      expect(find.text('Bob Nguyễn'), findsNWidgets(3));
      expect(find.text('địa chỉ shop X'), findsOneWidget);
      expect(find.text('mã OTP 123456'), findsOneWidget);
      expect(
        find.text('Tin nhắn đã thu hồi'),
        findsOneWidget,
        reason: 'tin recall → placeholder thay text gốc (FR-033)',
      );
    },
  );

  testWidgets('Tap entry → push /chat/<peerId>', (tester) async {
    final page = BookmarkListPage(
      items: [entry(bookmarkedMessage('m_1', 'click me'), 'Bob')],
      hasMore: false,
    );
    await tester.pumpWidget(wrap(_FakeChatRepo(page)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bob'));
    await tester.pumpAndSettle();

    expect(find.text('chat-stub'), findsOneWidget);
  });

  testWidgets('Cuộn tới đáy khi còn trang sau → nối thêm entry của trang 2', (
    tester,
  ) async {
    // given — trang 1 đầy (hasMore=true), trang 2 có 1 tin nữa
    final firstPage = BookmarkListPage(
      items: [
        for (int i = 0; i < 12; i++)
          entry(
            bookmarkedMessage('m_$i', 'tin trang 1 số $i'),
            'Bob',
            offsetMinutes: i,
          ),
      ],
      nextBefore: 1000,
      hasMore: true,
    );
    final secondPage = BookmarkListPage(
      items: [
        entry(
          bookmarkedMessage('m_p2', 'tin trang 2'),
          'Bob',
          offsetMinutes: 100,
        ),
      ],
      hasMore: false,
    );
    await tester.pumpWidget(
      wrap(_FakeChatRepo(firstPage, nextPage: secondPage)),
    );
    await tester.pumpAndSettle();
    expect(find.text('tin trang 2'), findsNothing);

    // when — cuộn xuống đáy
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();

    // then — trang sau được nối vào danh sách
    expect(find.text('tin trang 2'), findsOneWidget);
  });

  testWidgets(
    'Bấm ngôi sao trên entry → gọi setBookmark(false) + xoá khỏi list',
    (tester) async {
      // given — 1 tin đã thu hồi, không mở được nữa nên user muốn dọn
      final repo = _FakeChatRepo(
        BookmarkListPage(
          items: [
            entry(
              bookmarkedMessage('m_1', 'tin thu hồi', isRecalled: true),
              'Bob',
            ),
          ],
          hasMore: false,
        ),
      );
      await tester.pumpWidget(wrap(repo));
      await tester.pumpAndSettle();

      // when
      await tester.tap(find.byIcon(Icons.star));
      await tester.pumpAndSettle();

      // then
      expect(repo.setBookmarkCalls, [('m_1', false)]);
      expect(find.text('Tin nhắn đã thu hồi'), findsNothing);
      expect(
        find.textContaining('Chưa có tin nhắn quan trọng'),
        findsOneWidget,
      );
    },
  );
}
