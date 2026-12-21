import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/auth_repository.dart';
import 'package:chat_frontend/data/bookmark_repository.dart';
import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/media_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/data/models/bookmark_entry.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:chat_frontend/data/models/forward_request.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/data/models/message_search_filter.dart';
import 'package:chat_frontend/data/models/search_result.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/search_repository.dart';
import 'package:chat_frontend/features/chat/conversations_screen.dart';
import 'package:chat_frontend/features/chat/widgets/nav_rail.dart';
import 'package:chat_frontend/features/chat/widgets/add_conversation_modal.dart';
import 'package:chat_frontend/data/user_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:chat_frontend/services/auth_storage.dart';

import '../../helpers/feature013_chat_repo_stubs.dart';

class _FakeChatRepository
    with Feature013ChatRepoStubs
    implements
        MessageRepository,
        ConversationRepository,
        BookmarkRepository,
        MediaRepository,
        RoomRepository {
  _FakeChatRepository(this._listFn);
  final Future<List<ConversationSummary>> Function() _listFn;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();

  @override
  Future<List<ConversationSummary>> listConversations() => _listFn();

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
    List<String> messageIds, {
    required String? chatId,
  }) async => throw UnimplementedError();

  @override
  Future<ForwardResponse> forward(ForwardRequest request) async =>
      throw UnimplementedError();

  @override
  Future<BookmarkState> setBookmark(String messageId, bool bookmarked) async =>
      throw UnimplementedError();

  @override
  Future<BookmarkListPage> listBookmarks({int? limit, int? before}) async =>
      throw UnimplementedError();
}

class _FakeAuthRepository implements AuthRepository {
  @override
  Future<AuthResult> completeTwoFactorLogin(
    String challengeToken,
    String code,
  ) => throw UnimplementedError();

  @override
  Future<AuthResult> login(String u, String p) async =>
      throw UnimplementedError();

  @override
  Future<AuthResult> register(String u, String p, String d) async =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {}

  @override
  Future<AuthResult> changePassword(String o, String n) async =>
      throw UnimplementedError();
}

/// Fake repository cho global search. Pane sẽ chỉ gọi khi user gõ vào ô tìm
/// kiếm — các test chỉ verify behavior toggle pane nên chấp nhận trả empty.
class _FakeSearchRepository implements SearchRepository {
  @override
  Future<SearchResult> search(
    String q, {
    SearchScope scope = SearchScope.all,
    MessageSearchFilter filter = MessageSearchFilter.empty,
  }) async => SearchResult.empty;
}

class _FakeUserRepository implements UserRepository {
  @override
  Future<List<UserSummary>> search(String q) async => const [];

  @override
  Future<AppUser> fetchUserProfile(String userId) async =>
      throw UnimplementedError();
}

Widget _wrap(_FakeChatRepository repo, WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final router = GoRouter(
    initialLocation: '/conversations',
    routes: [
      GoRoute(
        path: '/conversations',
        // Như ChatShell bản máy tính: đầu cột (NavRail, chứa ô tìm kiếm và
        // nút soạn tin kiểu Viber) nằm trên danh sách.
        builder: (_, _) => const Scaffold(
          body: SizedBox(
            width: 300,
            child: Column(
              children: [
                NavRail(),
                Expanded(child: ConversationsScreen()),
              ],
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/chat/:peerId',
        builder: (_, state) =>
            Scaffold(body: Text('chat-stub-${state.pathParameters['peerId']}')),
      ),
      GoRoute(
        path: '/search/users',
        builder: (_, _) => const Scaffold(body: Text('add-friend-stub')),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => const Scaffold(body: Text('login-stub')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      // Có người dùng đang đăng nhập — state gắn theo tài khoản (danh sách
      // hội thoại, thẻ) chỉ dựng khi biết chủ phiên.
      currentAccountIdProvider.overrideWithValue('u_me'),
      messageRepositoryProvider.overrideWithValue(repo),
      conversationRepositoryProvider.overrideWithValue(repo),
      bookmarkRepositoryProvider.overrideWithValue(repo),
      mediaRepositoryProvider.overrideWithValue(repo),
      roomRepositoryProvider.overrideWithValue(repo),
      authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
      searchRepositoryProvider.overrideWithValue(_FakeSearchRepository()),
      userRepositoryProvider.overrideWithValue(_FakeUserRepository()),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
    ),
  );
}

ConversationSummary _conv({
  required String peerId,
  required String username,
  required String display,
  required String text,
  required int ts,
  required bool senderIsMe,
}) {
  return ConversationSummary(
    conversationId: 'c_$peerId',
    peer: UserSummary(id: peerId, username: username, displayName: display),
    lastMessage: LastMessagePreview(
      id: 'm_$peerId',
      text: text,
      ts: ts,
      senderIsMe: senderIsMe,
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  final now = DateTime.now().millisecondsSinceEpoch;

  testWidgets(
    'API trả rỗng → hiển thị empty state với CTA "Thêm cuộc trò chuyện"',
    (tester) async {
      await tester.pumpWidget(
        _wrap(_FakeChatRepository(() async => const []), tester),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chưa có cuộc trò chuyện'), findsOneWidget);
      expect(
        find.widgetWithText(FilledButton, 'Thêm cuộc trò chuyện'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Render list 3 item — đúng thứ tự theo data từ API', (
    tester,
  ) async {
    final items = [
      _conv(
        peerId: 'u_carol',
        username: 'carol',
        display: 'Carol Lê',
        text: 'mai gặp',
        ts: now,
        senderIsMe: false,
      ),
      _conv(
        peerId: 'u_bob',
        username: 'bob',
        display: 'Bob Trần',
        text: 'okie nhé',
        ts: now - 60000,
        senderIsMe: true,
      ),
    ];

    await tester.pumpWidget(
      _wrap(_FakeChatRepository(() async => items), tester),
    );
    await tester.pumpAndSettle();

    expect(find.text('Carol Lê'), findsOneWidget);
    expect(find.text('Bob Trần'), findsOneWidget);
    // Bob là tin của mình → có prefix "Bạn: "
    expect(find.textContaining('Bạn: okie nhé'), findsOneWidget);
    // Carol là tin của peer → KHÔNG có prefix "Bạn: "
    expect(find.textContaining('Bạn: mai gặp'), findsNothing);
    expect(find.textContaining('mai gặp'), findsOneWidget);
  });

  testWidgets('Tap item → điều hướng /chat/:peerId', (tester) async {
    final items = [
      _conv(
        peerId: 'u_bob',
        username: 'bob',
        display: 'Bob Trần',
        text: 'hi',
        ts: now,
        senderIsMe: false,
      ),
    ];

    await tester.pumpWidget(
      _wrap(_FakeChatRepository(() async => items), tester),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bob Trần'));
    await tester.pumpAndSettle();

    expect(find.text('chat-stub-u_bob'), findsOneWidget);
  });

  testWidgets(
    'Nhấn CTA "Thêm cuộc trò chuyện" trong empty state → hiển thị AddConversationModal',
    (tester) async {
      await tester.pumpWidget(
        _wrap(_FakeChatRepository(() async => const []), tester),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.widgetWithText(FilledButton, 'Thêm cuộc trò chuyện'),
      );
      await tester.pumpAndSettle();

      expect(find.byType(AddConversationModal), findsOneWidget);
    },
  );

  testWidgets(
    'Nút soạn tin ở đầu cột → "Thêm bạn" → hiển thị AddConversationModal',
    (tester) async {
      await tester.pumpWidget(
        _wrap(_FakeChatRepository(() async => const []), tester),
      );
      await tester.pumpAndSettle();

      // Kiểu Viber: nút soạn tin mở menu, chọn "Thêm bạn".
      await tester.tap(find.byTooltip('Thêm cuộc trò chuyện'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thêm bạn'));
      await tester.pumpAndSettle();

      expect(find.byType(AddConversationModal), findsOneWidget);
    },
  );

  testWidgets(
    'Bấm ô "Tìm kiếm" → search pane bật INLINE trong cùng cột (không push route)',
    (tester) async {
      final items = [
        _conv(
          peerId: 'u_bob',
          username: 'bob',
          display: 'Bob Trần',
          text: 'hi',
          ts: now,
          senderIsMe: false,
        ),
      ];
      await tester.pumpWidget(
        _wrap(_FakeChatRepository(() async => items), tester),
      );
      await tester.pumpAndSettle();

      // Khởi đầu: list hội thoại có Bob, không có TabBar search.
      expect(find.text('Bob Trần'), findsOneWidget);
      expect(find.text('Liên hệ'), findsNothing);

      await tester.tap(find.text('Tìm kiếm'));
      await tester.pumpAndSettle();

      // Sau khi bấm: 4 tab + nút Đóng hiện ra, list cũ bị thay thế.
      expect(find.text('Liên hệ'), findsOneWidget);
      expect(find.text('Tin nhắn'), findsOneWidget);
      expect(find.text('File'), findsOneWidget);
      expect(find.text('Đóng'), findsOneWidget);
      expect(find.text('Bob Trần'), findsNothing);
    },
  );

  testWidgets('Search pane bật → bấm "Đóng" → quay về list hội thoại', (
    tester,
  ) async {
    final items = [
      _conv(
        peerId: 'u_bob',
        username: 'bob',
        display: 'Bob Trần',
        text: 'hi',
        ts: now,
        senderIsMe: false,
      ),
    ];
    await tester.pumpWidget(
      _wrap(_FakeChatRepository(() async => items), tester),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tìm kiếm'));
    await tester.pumpAndSettle();
    expect(find.text('Liên hệ'), findsOneWidget);

    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();

    expect(find.text('Liên hệ'), findsNothing);
    expect(find.text('Bob Trần'), findsOneWidget);
  });

  testWidgets('API ném lỗi → hiển thị error view + nút "Thử lại"', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        _FakeChatRepository(
          () async => throw ApiException(500, 'INTERNAL_ERROR', 'oops'),
        ),
        tester,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Không tải được danh sách'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Thử lại'), findsOneWidget);
  });

  testWidgets(
    'Desktop: nhấn giữ ConversationTile → menu ngữ cảnh đầy đủ kiểu Zalo PC',
    (tester) async {
      // given — giả lập nền tảng desktop; mobile đi lối lớp phủ nhấn giữ riêng
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;

      final items = [
        _conv(
          peerId: 'u_bob',
          username: 'bob',
          display: 'Bob Trần',
          text: 'hi',
          ts: now,
          senderIsMe: false,
        ),
      ];
      await tester.pumpWidget(
        _wrap(_FakeChatRepository(() async => items), tester),
      );
      await tester.pumpAndSettle();

      // when
      await tester.longPress(find.text('Bob Trần'));
      await tester.pumpAndSettle();

      // then — menu giữ đủ mục như trước
      expect(find.text('Ghim hội thoại'), findsOneWidget);
      expect(find.text('Chuyển sang mục Khác'), findsOneWidget);
      expect(find.text('Phân loại'), findsOneWidget);
      expect(find.text('Đánh dấu chưa đọc'), findsOneWidget);
      expect(find.text('Thêm vào nhóm'), findsOneWidget);
      expect(find.text('Tắt thông báo'), findsOneWidget);
      expect(find.text('Ẩn cuộc trò chuyện'), findsOneWidget);
      expect(find.text('Tin nhắn tự xóa'), findsOneWidget);
      expect(find.text('Xóa hội thoại'), findsOneWidget);
      expect(find.text('Báo xấu'), findsOneWidget);

      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'Mobile: nhấn giữ ConversationTile → lớp phủ 6 mục kiểu Zalo mobile',
    (tester) async {
      // given — mặc định của flutter test là android, nói rõ ra cho dễ đọc
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      final items = [
        _conv(
          peerId: 'u_bob',
          username: 'bob',
          display: 'Bob Trần',
          text: 'hi',
          ts: now,
          senderIsMe: false,
        ),
      ];
      await tester.pumpWidget(
        _wrap(_FakeChatRepository(() async => items), tester),
      );
      await tester.pumpAndSettle();

      // when
      await tester.longPress(find.text('Bob Trần'));
      await tester.pumpAndSettle();

      // then — đúng 6 mục theo ảnh Zalo, KHÔNG có các mục chỉ có ở menu desktop
      expect(find.text('Đánh dấu chưa đọc'), findsOneWidget);
      expect(find.text('Ghim hội thoại'), findsOneWidget);
      expect(find.text('Tắt thông báo'), findsOneWidget);
      expect(find.text('Chuyển sang mục Khác'), findsOneWidget);
      expect(find.text('Ẩn cuộc trò chuyện'), findsOneWidget);
      expect(find.text('Xóa hội thoại'), findsOneWidget);

      expect(
        find.text('Báo xấu'),
        findsNothing,
        reason:
            'lớp phủ mobile gọn theo Zalo; mục hiếm dùng nằm ở bảng Tùy chọn',
      );
      expect(find.text('Xóa lịch sử trò chuyện'), findsNothing);
      expect(find.text('Tin nhắn tự xóa'), findsNothing);

      debugDefaultTargetPlatformOverride = null;
    },
  );
}
