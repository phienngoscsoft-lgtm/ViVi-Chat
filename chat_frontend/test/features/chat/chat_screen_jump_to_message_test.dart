import 'package:chat_frontend/data/appointment_repository.dart';
import 'package:chat_frontend/data/bookmark_repository.dart';
import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/media_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/features/chat/chat_screen.dart';
import 'package:chat_frontend/features/chat/search/chat_search_state.dart';
import 'package:chat_frontend/features/chat/state/conversation_ui_state.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/feature013_chat_repo_stubs.dart';

/// Nhảy tới một tin cũ khi mở từ "Tin nhắn quan trọng" / kết quả tìm kiếm.
///
/// Tin mốc nằm ngoài trang lịch sử đầu tiên, nên ChatScreen phải gọi history
/// với `until` rồi cuộn tới nó.
const _oldMessageId = 'msg_old';
const _oldMessageText = 'tin rất cũ đã đánh dấu';

const _errJumpToMessage = 'Chưa cuộn tới được tin nhắn — thử lại giúp mình';
const _errMessageNotFound = 'Không tìm thấy tin nhắn hoặc tin nhắn quá cũ';

/// Tin nhắn dài nhiều dòng — chiều cao thật lớn hơn hẳn ước lượng, và đủ dài
/// để vài chục tin đã vượt xa khung nhìn.
ChatMessage _filler(int index, {String? text}) => ChatMessage(
  id: 'msg_filler_$index',
  from: 'u_alice',
  to: 'u_bob',
  text: text ?? List.generate(12, (line) => 'dòng $line').join('\n'),
  ts: 600 + index,
);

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
  _FakeChatRepository({
    this.fillerCount = 0,
    this.historyDelay = Duration.zero,
    this.cachedMessages = const [],
    this.jumpWindow,
  });

  /// Số tin chèn giữa tin mốc và tin mới nhất — dựng lịch sử dài để kiểm tra
  /// việc cuộn tới một tin nằm ngoài vùng ListView đang dựng.
  final int fillerCount;

  /// Độ trễ mạng của mỗi lần gọi history.
  final Duration historyDelay;

  /// Tin có sẵn trong cache máy — màn chat vẽ ngay, không chờ mạng.
  final List<ChatMessage> cachedMessages;

  /// Thay cửa sổ `until` mặc định (tin mốc + [fillerCount] tin + tin mới nhất)
  /// khi test cần một bố cục chiều cao cụ thể.
  final List<ChatMessage>? jumpWindow;

  /// Giá trị `until` của mỗi lần gọi history — null nghĩa là trang đầu.
  final List<String?> historyUntilCalls = [];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();

  @override
  Future<ConversationInfo> getConversationInfoByPeer(String peerId) async {
    return ConversationInfo(
      conversationId: 'c_$peerId',
      type: 'dm',
      peer: UserSummary(id: peerId, username: peerId, displayName: peerId),
      isPinned: false,
      mediaCount: 0,
      fileCount: 0,
      linkCount: 0,
    );
  }

  @override
  Future<DmHistoryPage> historyDm(
    String peerId, {
    int? limit,
    String? before,
    String? until,
  }) async {
    historyUntilCalls.add(until);
    if (historyDelay > Duration.zero) await Future<void>.delayed(historyDelay);
    final recent = [
      ChatMessage(
        id: 'msg_new',
        from: 'u_alice',
        to: peerId,
        text: 'tin mới nhất',
        ts: 2000,
      ),
    ];
    if (until == null) {
      // Trang đầu KHÔNG chứa tin mốc → buộc phải nhảy bằng `until`.
      return DmHistoryPage(items: recent, nextBefore: 'msg_new', hasMore: true);
    }
    final customWindow = jumpWindow;
    if (customWindow != null) {
      return DmHistoryPage(
        items: [...customWindow, ...recent],
        nextBefore: _oldMessageId,
        hasMore: false,
      );
    }
    return DmHistoryPage(
      items: [
        ChatMessage(
          id: _oldMessageId,
          from: 'u_alice',
          to: peerId,
          text: _oldMessageText,
          ts: 500,
        ),
        for (int i = 0; i < fillerCount; i++)
          ChatMessage(
            id: 'msg_filler_$i',
            from: 'u_alice',
            to: peerId,
            // Nhiều dòng ngắn: chiều cao THẬT lớn hơn hẳn ước lượng (ước lượng
            // chia theo số ký tự, không đếm xuống dòng) — đúng kiểu tin làm cú
            // nhảy theo ước lượng bị trượt.
            text: List.generate(12, (line) => 'dòng $line').join('\n'),
            ts: 600 + i,
          ),
        ...recent,
      ],
      nextBefore: _oldMessageId,
      hasMore: false,
    );
  }

  @override
  Future<List<PinnedMessage>> listPinsDm(String peerId) async => const [];

  @override
  Future<List<ChatMessage>> getCachedMessages(String chatId) async =>
      cachedMessages;

  @override
  List<ChatMessage> getCachedMessagesSync(String chatId) => cachedMessages;

  @override
  Future<List<ConversationSummary>> listConversations() async => const [];

  @override
  Future<void> markConversationAsRead(
    String conversationId, {
    String? messageId,
  }) async {}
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

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  ProviderContainer containerWith(_FakeChatRepository repo) =>
      ProviderContainer(
        overrides: [
          // Có người dùng đang đăng nhập — state gắn theo tài khoản (danh sách
          // hội thoại, thẻ) chỉ dựng khi biết chủ phiên.
          currentAccountIdProvider.overrideWithValue('u_me'),
          authStorageProvider.overrideWithValue(_FakeAuthStorage()),
          messageRepositoryProvider.overrideWithValue(repo),
          conversationRepositoryProvider.overrideWithValue(repo),
          mediaRepositoryProvider.overrideWithValue(repo),
          bookmarkRepositoryProvider.overrideWithValue(repo),
          roomRepositoryProvider.overrideWithValue(repo),
          appointmentRepositoryProvider.overrideWithValue(repo),
          centrifugoServiceProvider.overrideWithValue(_FakeCentrifugoService()),
        ],
      );

  Widget chatApp(ProviderContainer container, String peerId) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: ChatScreen(peerId: peerId, peerDisplayName: peerId),
      ),
    );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  // Mỗi bước "bò" tốn một frame; pumpAndSettle không dùng được vì
  // VisibilityDetector trong khung chat luôn lên lịch frame mới.
  Future<void> pumpFrames(WidgetTester tester, int count) async {
    for (int frame = 0; frame < count; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  bool isInViewport(WidgetTester tester, Finder finder) {
    if (finder.evaluate().isEmpty) return false;
    final rect = tester.getRect(finder.first);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    return rect.top >= 0 && rect.bottom <= screen.height;
  }

  testWidgets(
    'Mở màn chat với yêu cầu nhảy tới tin đang treo → nạp lịch sử bằng `until` và hiện tin',
    (tester) async {
      // given — người dùng vừa bấm một tin đã đánh dấu của u_bob
      final repo = _FakeChatRepository();
      final container = containerWith(repo);
      addTearDown(container.dispose);
      container.read(highlightedMessageIdProvider.notifier).state =
          const MessageHighlight(messageId: _oldMessageId, peerId: 'u_bob');

      // when
      await tester.pumpWidget(chatApp(container, 'u_bob'));
      await settle(tester);

      // then
      expect(repo.historyUntilCalls, contains(_oldMessageId));
      expect(find.text(_oldMessageText), findsOneWidget);
    },
  );

  testWidgets(
    'Tin nằm sau 200 tin khác → vẫn cuộn tới đúng chỗ và tin hiện trong khung nhìn',
    (tester) async {
      // given — lịch sử dài hơn nhiều lần chiều cao khung nhìn, nên tin mốc
      // không được ListView dựng sẵn: buộc phải bò tới nơi.
      final repo = _FakeChatRepository(fillerCount: 200);
      final container = containerWith(repo);
      addTearDown(container.dispose);
      container.read(highlightedMessageIdProvider.notifier).state =
          const MessageHighlight(messageId: _oldMessageId, peerId: 'u_bob');

      // when
      await tester.pumpWidget(chatApp(container, 'u_bob'));
      await settle(tester);
      // Mỗi bước "bò" tốn một frame; pumpAndSettle không dùng được vì
      // VisibilityDetector trong khung chat luôn lên lịch frame mới.
      for (int frame = 0; frame < 120; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }

      // then — tin đích nằm trong khung nhìn, không chỉ được dựng đâu đó
      final target = find.text(_oldMessageText);
      expect(target, findsOneWidget);
      final rect = tester.getRect(target);
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(
        rect.top >= 0 && rect.bottom <= screen.height,
        isTrue,
        reason: 'tin phải hiện trong khung nhìn, vị trí thực tế: $rect',
      );
    },
  );

  testWidgets(
    'Wide layout đổi hội thoại không remount → vẫn nhảy tới tin của hội thoại mới',
    (tester) async {
      // given — đang mở chat với u_bob, ChatScreen đã mount
      final repo = _FakeChatRepository();
      final container = containerWith(repo);
      addTearDown(container.dispose);
      await tester.pumpWidget(chatApp(container, 'u_bob'));
      await settle(tester);
      repo.historyUntilCalls.clear();

      // when — bấm một tin đã đánh dấu thuộc hội thoại KHÁC: provider được set
      // trước, rồi cùng ChatScreen được dựng lại với peerId mới (State tái dùng)
      container.read(highlightedMessageIdProvider.notifier).state =
          const MessageHighlight(messageId: _oldMessageId, peerId: 'u_carol');
      await tester.pumpWidget(chatApp(container, 'u_carol'));
      await settle(tester);

      // then
      expect(
        repo.historyUntilCalls,
        contains(_oldMessageId),
        reason: 'didUpdateWidget phải đọc lại yêu cầu nhảy tới tin đang treo',
      );
      expect(find.text(_oldMessageText), findsOneWidget);
    },
  );

  testWidgets(
    'Hội thoại còn tin chưa đọc → cú cuộn tới tin chưa đọc không giành cú nhảy tới tin đã đánh dấu',
    (tester) async {
      // given — đang mở u_carol. u_bob có cache (không chứa tin mốc) và 3 tin
      // chưa đọc; lịch sử mạng về cùng lúc với cửa sổ nhảy tới tin, nên cú
      // cuộn-unread rơi đúng lúc đang bò tới tin mốc.
      final repo = _FakeChatRepository(
        fillerCount: 120,
        historyDelay: const Duration(milliseconds: 200),
        cachedMessages: [for (int i = 80; i < 120; i++) _filler(i)],
      );
      final container = containerWith(repo);
      addTearDown(container.dispose);
      await tester.pumpWidget(chatApp(container, 'u_carol'));
      await settle(tester);

      // when — bấm tin đã đánh dấu của u_bob
      container.read(pendingUnreadSnapshotProvider.notifier).state = {
        'u_bob': 3,
      };
      container.read(highlightedMessageIdProvider.notifier).state =
          const MessageHighlight(messageId: _oldMessageId, peerId: 'u_bob');
      await tester.pumpWidget(chatApp(container, 'u_bob'));
      await settle(tester);
      await pumpFrames(tester, 200);

      // then — tới đúng tin mốc, không báo lỗi cuộn
      expect(find.text(_errJumpToMessage), findsNothing);
      expect(
        isInViewport(tester, find.text(_oldMessageText)),
        isTrue,
        reason: 'tin mốc phải nằm trong khung nhìn',
      );
      // Toast tự tắt sau 2 giây — chờ hết để không còn timer treo.
      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'Bấm tin cũ (đang tải) rồi bấm ngay tin khác → đứng ở tin bấm sau, lượt trước dừng im lặng',
    (tester) async {
      // given — tin bấm sau có sẵn trong cache; tin mốc cũ phải tải từ server
      const laterTargetText = 'tin bấm sau cùng';
      final repo = _FakeChatRepository(
        fillerCount: 120,
        historyDelay: const Duration(milliseconds: 300),
        cachedMessages: [
          for (int i = 80; i < 120; i++)
            _filler(i, text: i == 85 ? laterTargetText : null),
        ],
      );
      final container = containerWith(repo);
      addTearDown(container.dispose);
      await tester.pumpWidget(chatApp(container, 'u_bob'));
      await settle(tester);

      // when — bấm tin mốc cũ, lúc cửa sổ lịch sử còn đang tải thì bấm tin khác
      container.read(highlightedMessageIdProvider.notifier).state =
          const MessageHighlight(messageId: _oldMessageId, peerId: 'u_bob');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      container.read(highlightedMessageIdProvider.notifier).state =
          const MessageHighlight(messageId: 'msg_filler_85', peerId: 'u_bob');
      await tester.pump();
      // Đủ lâu để cửa sổ của lượt đầu về (300ms) và mọi vòng cuộn kết thúc.
      await pumpFrames(tester, 200);

      // then
      expect(
        isInViewport(tester, find.text(laterTargetText)),
        isTrue,
        reason: 'lần bấm sau cùng phải thắng',
      );
      expect(
        isInViewport(tester, find.text(_oldMessageText)),
        isFalse,
        reason: 'lượt bị thay thế không được kéo khung chat về tin mốc',
      );
      expect(find.text(_errJumpToMessage), findsNothing);
      expect(find.text(_errMessageNotFound), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'Bấm "Hủy" khi đang tải tin cũ → tắt lớp phủ ngay, không nhảy, không báo lỗi',
    (tester) async {
      // given
      final repo = _FakeChatRepository(
        fillerCount: 120,
        historyDelay: const Duration(milliseconds: 300),
      );
      final container = containerWith(repo);
      addTearDown(container.dispose);
      await tester.pumpWidget(chatApp(container, 'u_bob'));
      await settle(tester);
      container.read(highlightedMessageIdProvider.notifier).state =
          const MessageHighlight(messageId: _oldMessageId, peerId: 'u_bob');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Đang mở tin nhắn…'), findsOneWidget);

      // when
      await tester.tap(find.widgetWithText(TextButton, 'Hủy'));
      await tester.pump();

      // then — lớp phủ tắt ngay, không đợi request đang bay
      expect(find.text('Đang mở tin nhắn…'), findsNothing);
      await pumpFrames(tester, 60);
      expect(isInViewport(tester, find.text(_oldMessageText)), isFalse);
      expect(find.text(_errJumpToMessage), findsNothing);
      expect(find.text(_errMessageNotFound), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'Bước bò vượt quá đầu danh sách (khung nhìn kẹt giữa một tin rất cao) → kéo về trong biên rồi vẫn tới tin',
    (tester) async {
      // given — giữa tin mốc và hiện tại có một tin cao gấp nhiều lần khung
      // nhìn. Đứng giữa tin đó thì chỉ dựng được đúng một tin, nên chiều cao
      // "đo được" bị tính bằng cả khung nhìn và bước nhảy vượt quá đầu thật
      // của danh sách (maxScrollExtent của ListView chỉ là ước lượng).
      final repo = _FakeChatRepository(
        jumpWindow: [
          ChatMessage(
            id: _oldMessageId,
            from: 'u_alice',
            to: 'u_bob',
            text: _oldMessageText,
            ts: 500,
          ),
          for (int i = 0; i < 30; i++) _filler(i, text: 'tin ngắn cũ $i'),
          _filler(
            100,
            text: List.generate(200, (line) => 'dòng $line').join('\n'),
          ),
          for (int i = 200; i < 230; i++) _filler(i, text: 'tin ngắn mới $i'),
        ],
      );
      final container = containerWith(repo);
      addTearDown(container.dispose);
      container.read(highlightedMessageIdProvider.notifier).state =
          const MessageHighlight(messageId: _oldMessageId, peerId: 'u_bob');

      // when
      await tester.pumpWidget(chatApp(container, 'u_bob'));
      await settle(tester);
      await pumpFrames(tester, 120);

      // then
      expect(find.text(_errJumpToMessage), findsNothing);
      expect(
        isInViewport(tester, find.text(_oldMessageText)),
        isTrue,
        reason: 'tin mốc phải nằm trong khung nhìn',
      );
      await tester.pump(const Duration(seconds: 3));
    },
    // Android kéo cứng về biên, macOS nảy qua biên rồi bật lại — lỗi gặp
    // trên bản macOS, chạy cả hai kiểu cuộn.
    variant: TargetPlatformVariant(const {
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
  );
}
