// Benchmark rebuild của ChatScreen với hội thoại 300 tin nhắn.
//
// Đo 2 thứ khi MỘT provider không liên quan nội dung tin nhắn thay đổi
// (presence — chat_screen.dart:2209 watch cả map userPresenceProvider):
//   1. ChatScreen + MessageBubble có rebuild không, bao nhiêu cái (đếm chính
//      xác bằng debugOnRebuildDirtyWidget).
//   2. Thời gian một lượt pump rebuild — bao gồm _buildItems() quét lại toàn
//      bộ 300 tin (chat_screen.dart:2415) + parseInlineMarkdown cho các bubble
//      hiển thị.
//
// LƯU Ý: chạy trong VM debug nên thời gian tuyệt đối chỉ để tham chiếu;
// số lần rebuild là chính xác tuyệt đối.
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
import 'package:chat_frontend/features/chat/state/user_presence_state.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chat_frontend/data/models/user_presence.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../helpers/feature013_chat_repo_stubs.dart';

const _messageCount = 300;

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
  Future<ConversationInfo> getConversationInfoByPeer(String peerId) async {
    return ConversationInfo(
      conversationId: 'c_alice_bob',
      type: 'dm',
      peer: const UserSummary(id: 'u_bob', username: 'bob', displayName: 'Bob'),
      peerLastReadMessageId: null,
      peerLastReadMessageTs: null,
      isPinned: false,
      mediaCount: 0,
      fileCount: 0,
      linkCount: 0,
    );
  }

  /// 300 tin — mô phỏng phiên chat dài đã cuộn/load nhiều trang lịch sử.
  @override
  Future<DmHistoryPage> historyDm(
    String peerId, {
    int? limit,
    String? before,
    String? until,
  }) async {
    final items = List.generate(_messageCount, (i) {
      final withMarkdown = i % 4 == 0;
      final text = withMarkdown
          ? 'Tin số $i: *quan trọng* — xem https://example.com/task/$i và '
                'sửa `config_$i.yaml` theo góp ý _hôm qua_ nhé.'
          : 'Tin số $i: nội dung trao đổi bình thường, độ dài giống thật.';
      return ChatMessage(
        id: 'msg_$i',
        from: i.isEven ? 'u_alice' : 'u_bob',
        to: i.isEven ? 'u_bob' : 'u_alice',
        text: text,
        ts: 1751932800000 + i * 60000,
      );
    });
    return DmHistoryPage(items: items, nextBefore: null, hasMore: false);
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
    // visibility_detector đặt timer 500ms sau mỗi frame — tắt để test không
    // kết thúc với pending timer.
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
  });

  testWidgets('ChatScreen 300 tin — presence đổi làm gì rebuild, tốn bao lâu?', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fakeRepo = _FakeChatRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // Có người dùng đang đăng nhập — state gắn theo tài khoản (danh sách
          // hội thoại, thẻ) chỉ dựng khi biết chủ phiên.
          currentAccountIdProvider.overrideWithValue('u_me'),
          authStorageProvider.overrideWithValue(_FakeAuthStorage()),
          messageRepositoryProvider.overrideWithValue(fakeRepo),
          conversationRepositoryProvider.overrideWithValue(fakeRepo),
          mediaRepositoryProvider.overrideWithValue(fakeRepo),
          bookmarkRepositoryProvider.overrideWithValue(fakeRepo),
          roomRepositoryProvider.overrideWithValue(fakeRepo),
          appointmentRepositoryProvider.overrideWithValue(fakeRepo),
          centrifugoServiceProvider.overrideWithValue(_FakeCentrifugoService()),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('vi'),
          home: ChatScreen(peerId: 'u_bob', peerDisplayName: 'Bob'),
        ),
      ),
    );

    // Chờ bootstrap + load lịch sử.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));

    final visibleBubbles = tester
        .widgetList<MessageBubble>(find.byType(MessageBubble))
        .length;
    expect(
      visibleBubbles,
      greaterThan(0),
      reason: 'Lịch sử phải render được bubble',
    );

    var chatScreenRebuilds = 0;
    var bubbleRebuilds = 0;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      if (element.widget is ChatScreen) chatScreenRebuilds++;
      if (element.widget is MessageBubble) bubbleRebuilds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ChatScreen)),
    );
    final presence = container.read(userPresenceProvider.notifier);

    // Baseline: pump không có gì thay đổi — khung tham chiếu cho wall time.
    final baselineWatch = Stopwatch()..start();
    await tester.pump();
    baselineWatch.stop();

    // Kịch bản: presence của một user KHÔNG liên quan hội thoại này thay đổi
    // 6 lần (online/offline xen kẽ để map thực sự đổi). Trung bình wall time.
    const rounds = 6;
    chatScreenRebuilds = 0;
    bubbleRebuilds = 0;
    final rebuildWatch = Stopwatch();
    for (var i = 0; i < rounds; i++) {
      presence.applyServerPresence({
        'u_stranger_khac_phong': UserPresence(online: i.isEven),
      });
      rebuildWatch.start();
      await tester.pump();
      rebuildWatch.stop();
    }
    final avgRebuildMs = rebuildWatch.elapsedMicroseconds / rounds / 1000;

    // Kịch bản C: presence của CHÍNH peer (u_bob) đổi — ChatScreen rebuild
    // hợp lệ (header đổi trạng thái online). Đo chi phí một lượt rebuild
    // toàn màn hình → thấy hiệu quả memoize _buildItems.
    var chatScreenRebuildsPeer = 0;
    var bubbleRebuildsPeer = 0;
    final peerWatch = Stopwatch();
    final savedCounts = (chatScreenRebuilds, bubbleRebuilds);
    for (var i = 0; i < rounds; i++) {
      presence.applyServerPresence({
        'u_bob': UserPresence(online: i.isEven),
      });
      peerWatch.start();
      await tester.pump();
      peerWatch.stop();
    }
    chatScreenRebuildsPeer = chatScreenRebuilds - savedCounts.$1;
    bubbleRebuildsPeer = bubbleRebuilds - savedCounts.$2;
    final avgPeerMs = peerWatch.elapsedMicroseconds / rounds / 1000;
    chatScreenRebuilds = savedCounts.$1;
    bubbleRebuilds = savedCounts.$2;

    debugPrint('\n== ChatScreen $_messageCount tin — presence user LẠ đổi ==');
    debugPrint('Bubble đang hiển thị:            $visibleBubbles');
    debugPrint(
      'ChatScreen rebuild:              '
      '${chatScreenRebuilds ~/ rounds}/lần (lý tưởng: 0)',
    );
    debugPrint(
      'MessageBubble rebuild:           '
      '${bubbleRebuilds ~/ rounds}/lần (lý tưởng: 0)',
    );
    debugPrint(
      'Wall time mỗi lượt rebuild:      ${avgRebuildMs.toStringAsFixed(1)} ms '
      '(gồm _buildItems quét $_messageCount tin + parse markdown bubble hiển thị)',
    );
    debugPrint(
      'Wall time pump không đổi gì:     '
      '${(baselineWatch.elapsedMicroseconds / 1000).toStringAsFixed(1)} ms',
    );
    debugPrint(
      '\n== ChatScreen $_messageCount tin — presence CHÍNH PEER đổi ==',
    );
    debugPrint(
      'ChatScreen rebuild:              '
      '${chatScreenRebuildsPeer ~/ rounds}/lần (hợp lệ — header đổi)',
    );
    debugPrint(
      'MessageBubble rebuild:           ${bubbleRebuildsPeer ~/ rounds}/lần',
    );
    debugPrint(
      'Wall time mỗi lượt rebuild:      ${avgPeerMs.toStringAsFixed(1)} ms',
    );
  });
}
