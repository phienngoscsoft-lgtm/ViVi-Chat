import 'package:chat_frontend/data/appointment_repository.dart';
import 'package:chat_frontend/data/bookmark_repository.dart';
import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/media_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/data/my_documents_repository.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/features/chat/chat_screen.dart';
import 'package:chat_frontend/features/chat/state/conversations_notifier.dart';
import 'package:chat_frontend/features/chat/widgets/message_mark_icons.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/feature013_chat_repo_stubs.dart';

const _storeId = 'c_kho_alice';
const _pageSize = 50;

class _FakeAuthStorage implements AuthStorage {
  @override
  Future<String?> readUserId() async => 'u_alice';
  @override
  String? get currentUserId => 'u_alice';
  @override
  bool get isSessionLoaded => true;
  @override
  String? get currentToken => 'tok_test';
  @override
  Future<void> ensureSessionLoaded() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeChatRepository
    with Feature013ChatRepoStubs
    implements
        MessageRepository,
        ConversationRepository,
        MediaRepository,
        BookmarkRepository,
        RoomRepository,
        AppointmentRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();

  @override
  Future<List<ChatMessage>> getCachedMessages(String chatId) async => const [];

  @override
  Future<List<ConversationSummary>> listConversations() async => const [
    ConversationSummary(
      conversationId: _storeId,
      type: 'self',
      lastMessage: LastMessagePreview(
        id: 'm1',
        senderIsMe: true,
        text: 'Ghi chú 1',
        ts: 1001,
      ),
    ),
  ];

  @override
  Future<void> markConversationAsRead(
    String conversationId, {
    String? messageId,
  }) async {}
}

/// Kho trả lịch sử mới → cũ và phân trang theo `before` như server.
class _FakeMyDocumentsRepository implements MyDocumentsRepository {
  _FakeMyDocumentsRepository({required this.newestFirst});

  final List<ChatMessage> newestFirst;

  /// Mốc của từng lượt xin trang cũ, theo thứ tự gọi.
  final List<String> requestedCursors = [];

  @override
  Future<List<ChatMessage>> fetchHistory({
    String? before,
    String? until,
    int? limit,
  }) async {
    if (before != null) requestedCursors.add(before);
    // Mạng thật luôn về sau khung hình đầu; trả ngay thì trạng thái nạp lúc chưa
    // widget nào lắng nghe và bị autoDispose xoá mất.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final start = before == null
        ? 0
        : newestFirst.indexWhere((message) => message.id == before) + 1;
    return newestFirst.skip(start).take(limit ?? _pageSize).toList();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeCentrifugoService implements CentrifugoService {
  @override
  CentrifugoState get currentState => CentrifugoState.connected;
  @override
  Stream<CentrifugoState> get stateStream =>
      Stream.value(CentrifugoState.connected);
  @override
  Future<void> connect() async {}
  @override
  Stream<ChatEvent> subscribeDm(String channel) => const Stream.empty();
  @override
  Stream<ChatEvent> subscribeChannel(String channel) => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ChatMessage _storedNote(int index, {bool isBookmarked = false}) => ChatMessage(
  id: 'm$index',
  from: 'u_alice',
  to: _storeId,
  text: 'Ghi chú $index',
  ts: 1000 + index,
  isBookmarked: isBookmarked,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final bookmarkedStar = find.byWidgetPredicate(
    (widget) => widget is MessageMarkIcons && widget.isBookmarked,
  );

  Future<void> openStore(
    WidgetTester tester,
    MyDocumentsRepository documents,
  ) async {
    final repo = _FakeChatRepository();
    final container = ProviderContainer(
      overrides: [
        currentAccountIdProvider.overrideWithValue('u_alice'),
        authStorageProvider.overrideWithValue(_FakeAuthStorage()),
        messageRepositoryProvider.overrideWithValue(repo),
        conversationRepositoryProvider.overrideWithValue(repo),
        mediaRepositoryProvider.overrideWithValue(repo),
        bookmarkRepositoryProvider.overrideWithValue(repo),
        roomRepositoryProvider.overrideWithValue(repo),
        appointmentRepositoryProvider.overrideWithValue(repo),
        myDocumentsRepositoryProvider.overrideWithValue(documents),
        centrifugoServiceProvider.overrideWithValue(_FakeCentrifugoService()),
      ],
    );
    addTearDown(container.dispose);
    // Khung chat nhận ra kho nhờ danh sách hội thoại đã tải sẵn.
    container.listen(conversationsProvider, (_, _) {});
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(conversationsProvider).valueOrNull, hasLength(1));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: const ChatScreen(
            peerId: _storeId,
            peerDisplayName: 'My Documents',
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('Mở lại kho có tin đã đánh dấu → dấu sao vẫn hiện', (
    tester,
  ) async {
    await openStore(
      tester,
      _FakeMyDocumentsRepository(
        newestFirst: [_storedNote(2), _storedNote(1, isBookmarked: true)],
      ),
    );

    expect(
      find.textContaining('Ghi chú 1', findRichText: true),
      findsOneWidget,
    );
    expect(bookmarkedStar, findsOneWidget);

    await unmount(tester);
  });

  /// Kéo dòng thời gian về phía tin cũ tới khi thấy [target].
  Future<void> scrollUpUntilVisible(
    WidgetTester tester,
    Finder target, {
    required String newestText,
  }) async {
    // Không lấy Scrollable đầu tiên: đó là thanh tab của kho.
    final timeline = Scrollable.of(
      tester.element(find.textContaining(newestText, findRichText: true)),
    );
    for (int i = 0; i < 60 && target.evaluate().isEmpty; i++) {
      await tester.drag(find.byWidget(timeline.widget), const Offset(0, 500));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  testWidgets('Cuộn lên trang cũ có tin đã đánh dấu → dấu sao hiện', (
    tester,
  ) async {
    await openStore(
      tester,
      _FakeMyDocumentsRepository(
        newestFirst: [
          for (int i = _pageSize; i > 0; i--) _storedNote(i),
          _storedNote(0, isBookmarked: true),
        ],
      ),
    );
    expect(bookmarkedStar, findsNothing);

    final oldestNote = find.text('Ghi chú 0', findRichText: true);
    await scrollUpUntilVisible(
      tester,
      oldestNote,
      newestText: 'Ghi chú $_pageSize',
    );

    expect(oldestNote, findsOneWidget);
    expect(bookmarkedStar, findsOneWidget);

    await unmount(tester);
  });

  testWidgets(
    'Kho 3 trang → cuộn tới được tin cũ nhất, mỗi trang tải một lần',
    (tester) async {
      const noteCount = 2 * _pageSize + 20;
      final documents = _FakeMyDocumentsRepository(
        newestFirst: [for (int i = noteCount; i > 0; i--) _storedNote(i)],
      );
      await openStore(tester, documents);

      final oldestNote = find.text('Ghi chú 1', findRichText: true);
      await scrollUpUntilVisible(
        tester,
        oldestNote,
        newestText: 'Ghi chú $noteCount',
      );

      expect(oldestNote, findsOneWidget);
      // Tin cũ nhất của trang vừa tải: 120..71, rồi 70..21.
      expect(documents.requestedCursors, ['m71', 'm21']);

      await unmount(tester);
    },
  );
}
