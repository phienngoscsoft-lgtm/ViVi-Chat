import 'dart:async';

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
import 'package:chat_frontend/features/chat/message_retention_window.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../helpers/feature013_chat_repo_stubs.dart';

/// Cửa sổ trượt của danh sách tin nhắn giữ trong RAM.
///
/// Một hội thoại cuộn ngược nhiều trang sẽ tích luỹ tin không giới hạn. Khi
/// người dùng đã quay về đáy, ChatScreen phải nhả phần cũ và lùi con trỏ phân
/// trang về tin cũ nhất còn giữ để cuộn lên vẫn nạp lại được đúng chỗ.
const String _peerId = 'u_bob';

/// Dài hơn trần + khoảng đệm để chắc chắn kích hoạt một lượt cắt.
const int _loadedHistoryCount = kMaxRetainedMessages + kMessageTrimSlack + 20;

String _historyMessageId(int index) =>
    'msg_${index.toString().padLeft(4, '0')}';

class _FakeAuthStorage implements AuthStorage {
  @override
  Future<String?> readUserId() async => 'u_me';
  @override
  String? get currentUserId => 'u_me';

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
  /// Giá trị `before` của mỗi lần xin thêm lịch sử — null nghĩa là trang đầu.
  final List<String?> historyBeforeCalls = [];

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
    historyBeforeCalls.add(before);
    if (before != null) {
      // Trang cũ hơn nạp lại sau khi cắt — nội dung không quan trọng với test.
      return const DmHistoryPage(items: [], nextBefore: null, hasMore: false);
    }
    return DmHistoryPage(
      items: [
        for (int i = 0; i < _loadedHistoryCount; i++)
          ChatMessage(
            id: _historyMessageId(i),
            from: _peerId,
            to: 'u_me',
            text: 'tin $i',
            ts: 1000 + i,
          ),
      ],
      // hasMore=false để phép thử không thể "ăn may": chỉ khi cửa sổ trượt bật
      // lại cờ này thì cú cuộn lên sau đó mới xin thêm lịch sử.
      nextBefore: _historyMessageId(0),
      hasMore: false,
    );
  }

  @override
  Future<List<PinnedMessage>> listPinsDm(String peerId) async => const [];

  @override
  Future<List<ChatMessage>> getCachedMessages(String chatId) async => const [];

  @override
  Future<List<ConversationSummary>> listConversations() async => const [];

  @override
  Future<void> markConversationAsRead(
    String conversationId, {
    String? messageId,
  }) async {}
}

class _FakeCentrifugoService implements CentrifugoService {
  final _events = StreamController<ChatEvent>.broadcast();

  void emit(ChatEvent event) => _events.add(event);

  Future<void> close() => _events.close();

  @override
  CentrifugoState get currentState => CentrifugoState.connected;

  @override
  Stream<CentrifugoState> get stateStream =>
      Stream.value(CentrifugoState.connected);

  @override
  Future<void> connect() async {}

  @override
  Stream<ChatEvent> subscribeDm(String channel) => _events.stream;

  @override
  Stream<ChatEvent> subscribeChannel(String channel) => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Bong bóng tin nhắn bọc trong VisibilityDetector; timer gom mặc định 500ms
    // của nó còn treo lúc tháo cây widget và làm test đỏ.
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
  });

  ProviderContainer containerWith(
    _FakeChatRepository repo,
    _FakeCentrifugoService centrifugo,
  ) => ProviderContainer(
    overrides: [
      currentAccountIdProvider.overrideWithValue('u_me'),
      authStorageProvider.overrideWithValue(_FakeAuthStorage()),
      messageRepositoryProvider.overrideWithValue(repo),
      conversationRepositoryProvider.overrideWithValue(repo),
      mediaRepositoryProvider.overrideWithValue(repo),
      bookmarkRepositoryProvider.overrideWithValue(repo),
      roomRepositoryProvider.overrideWithValue(repo),
      appointmentRepositoryProvider.overrideWithValue(repo),
      centrifugoServiceProvider.overrideWithValue(centrifugo),
    ],
  );

  Widget chatApp(ProviderContainer container) => UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: const ChatScreen(peerId: _peerId, peerDisplayName: 'Bob'),
    ),
  );

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  /// ScrollController thật của khung tin nhắn — thao tác trực tiếp thay vì
  /// `drag`, vì với vài trăm tin thì phải kéo hàng chục lần mới tới đầu list.
  ScrollController messageListController(WidgetTester tester) {
    final listView = tester.widget<ListView>(find.byType(ListView).first);
    return listView.controller!;
  }

  testWidgets(
    'Lịch sử vượt trần và người dùng đang ở đáy → nhả phần cũ, cuộn lên xin lại từ tin cũ nhất còn giữ',
    (tester) async {
      // given — mở hội thoại có sẵn hơn 500 tin, màn dừng ở đáy
      final repo = _FakeChatRepository();
      final centrifugo = _FakeCentrifugoService();
      addTearDown(centrifugo.close);
      final container = containerWith(repo, centrifugo);
      addTearDown(container.dispose);

      await tester.pumpWidget(chatApp(container));
      await settle(tester);
      expect(repo.historyBeforeCalls, [null]);

      // when — một tin mới tới trong lúc đang ở đáy, kích cửa sổ trượt
      centrifugo.emit(
        const ChatMessageEvent(
          ChatMessage(
            id: 'msg_live',
            from: _peerId,
            to: 'u_me',
            text: 'tin mới',
            ts: 999999,
          ),
        ),
      );
      await settle(tester);

      // then — cuộn ngược lên phải xin tiếp từ tin cũ nhất CÒN GIỮ, không phải
      // từ tin đầu tiên đã nạp lúc mở (nó đã bị nhả khỏi RAM).
      final controller = messageListController(tester);
      for (int step = 0; step < 20; step++) {
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pump();
        if (repo.historyBeforeCalls.length > 1) break;
      }
      await settle(tester);

      final droppedCount = _loadedHistoryCount + 1 - kMaxRetainedMessages;
      expect(
        repo.historyBeforeCalls.last,
        _historyMessageId(droppedCount),
        reason: 'con trỏ phân trang phải lùi về tin cũ nhất còn trong RAM',
      );

      // Các timer nội bộ của màn chat (debounce đánh dấu đã đọc, tự tắt
      // highlight) phải bắn xong trước khi tree bị tháo.
      await tester.pump(const Duration(seconds: 5));
    },
  );

  testWidgets(
    'Đang cuộn xem lịch sử cũ → không nhả tin, con trỏ phân trang giữ nguyên',
    (tester) async {
      // given
      final repo = _FakeChatRepository();
      final centrifugo = _FakeCentrifugoService();
      addTearDown(centrifugo.close);
      final container = containerWith(repo, centrifugo);
      addTearDown(container.dispose);

      await tester.pumpWidget(chatApp(container));
      await settle(tester);

      // when — người dùng đang đọc lịch sử cũ (không ở đáy) thì tin mới tới
      final controller = messageListController(tester);
      for (int step = 0; step < 20; step++) {
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pump();
      }
      centrifugo.emit(
        const ChatMessageEvent(
          ChatMessage(
            id: 'msg_live',
            from: _peerId,
            to: 'u_me',
            text: 'tin mới',
            ts: 999999,
          ),
        ),
      );
      await settle(tester);

      // then — không cắt gì nên `hasMore` vẫn là false của trang đầu: dù đã ở
      // sát đầu danh sách, màn chat không xin thêm lịch sử lần nào nữa.
      expect(repo.historyBeforeCalls, [null]);

      await tester.pump(const Duration(seconds: 5));
    },
  );
}
