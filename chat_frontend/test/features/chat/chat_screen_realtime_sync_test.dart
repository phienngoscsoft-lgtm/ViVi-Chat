import 'dart:async';

import 'package:chat_frontend/core/utils/focus_tracker.dart';
import 'package:chat_frontend/data/appointment_repository.dart';
import 'package:chat_frontend/data/bookmark_repository.dart';
import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/media_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/data/models/shared_item.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/features/chat/chat_screen.dart';
import 'package:chat_frontend/features/chat/info/conversation_info_state.dart';
import 'package:chat_frontend/features/chat/state/active_peer_state.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:flutter/material.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../helpers/feature013_chat_repo_stubs.dart';

/// Khung chat đang mở phải thấy đủ tin kể cả khi realtime có khoảng hở.
///
/// Khung chat chỉ tải lịch sử một lần lúc mở rồi trông vào realtime, nên mọi
/// tin lọt realtime đều thiếu mãi tới khi mở lại hội thoại — trong khi danh
/// sách hội thoại (có đồng bộ riêng) vẫn hiện tin đó.
const String _peerId = 'u_bob';

ChatMessage _peerMessage(String id, String text, int ts) =>
    ChatMessage(id: id, from: _peerId, to: 'u_me', text: text, ts: ts);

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
  /// Tin đang có trên server — mỗi lần xin trang đầu trả về đúng danh sách này.
  final List<ChatMessage> serverMessages = [
    _peerMessage('msg_old', 'tin cũ', 1000),
  ];

  /// Giữ lần xin lịch sử đầu tiên cho tới khi test cho phép.
  Completer<void>? firstHistoryGate;

  int latestPageRequests = 0;

  /// Số lần panel thông tin xin số đếm / kho tệp từ server.
  int infoFetches = 0;
  int fileFetches = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();

  @override
  Future<ConversationInfo> getConversationInfo(String conversationId) {
    infoFetches++;
    return super.getConversationInfo(conversationId);
  }

  @override
  Future<Page<FileItem>> listConversationFiles(
    String conversationId, {
    int limit = 5,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
    String? fileType,
  }) {
    fileFetches++;
    return super.listConversationFiles(conversationId, limit: limit);
  }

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
    if (before != null) {
      return const DmHistoryPage(items: [], nextBefore: null, hasMore: false);
    }
    latestPageRequests++;
    final snapshot = List<ChatMessage>.of(serverMessages);
    final gate = firstHistoryGate;
    if (latestPageRequests == 1 && gate != null) await gate.future;
    return DmHistoryPage(items: snapshot, nextBefore: null, hasMore: false);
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
  final _states = StreamController<CentrifugoState>.broadcast();

  bool failConnect = false;

  void emit(ChatEvent event) => _events.add(event);
  void emitState(CentrifugoState state) => _states.add(state);

  Future<void> close() async {
    await _events.close();
    await _states.close();
  }

  @override
  CentrifugoState get currentState => CentrifugoState.connected;

  @override
  Stream<CentrifugoState> get stateStream => _states.stream;

  @override
  Future<void> connect() async {
    if (failConnect) throw Exception('mạng lỗi');
  }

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

  Widget chatApp(ProviderContainer container, {Key? screenKey}) =>
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: ChatScreen(
            key: screenKey,
            peerId: _peerId,
            peerDisplayName: 'Bob',
          ),
        ),
      );

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  /// Các timer nội bộ (debounce đã đọc, toast lỗi) phải bắn xong trước khi tháo cây.
  Future<void> drainTimers(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 5));

  ({
    _FakeChatRepository repo,
    _FakeCentrifugoService centrifugo,
    ProviderContainer container,
  })
  arrange() {
    final repo = _FakeChatRepository();
    final centrifugo = _FakeCentrifugoService();
    addTearDown(centrifugo.close);
    final container = containerWith(repo, centrifugo);
    addTearDown(container.dispose);
    return (repo: repo, centrifugo: centrifugo, container: container);
  }

  group('Mở hội thoại', () {
    testWidgets(
      'Tin realtime tới trong lúc lịch sử đang tải → vẫn hiện trong khung chat',
      (tester) async {
        // given — server chậm trả lịch sử
        final (:repo, :centrifugo, :container) = arrange();
        repo.firstHistoryGate = Completer<void>();
        await tester.pumpWidget(chatApp(container));
        await tester.pump();
        await tester.pump();

        // when — tin mới tới trước khi lịch sử (chụp từ trước đó) về
        centrifugo.emit(
          ChatMessageEvent(_peerMessage('msg_live', 'tin vừa tới', 2000)),
        );
        repo.firstHistoryGate!.complete();
        await settle(tester);

        // then
        expect(find.textContaining('tin vừa tới'), findsOneWidget);
        expect(find.textContaining('tin cũ'), findsOneWidget);
        await drainTimers(tester);
      },
    );

    testWidgets(
      'Kết nối realtime lỗi lúc mở → khung chat vẫn nghe và nhận tin khi nối lại được',
      (tester) async {
        // given
        final (repo: _, :centrifugo, :container) = arrange();
        centrifugo.failConnect = true;
        await tester.pumpWidget(chatApp(container));
        await settle(tester);

        // when
        centrifugo.emit(
          ChatMessageEvent(
            _peerMessage('msg_live', 'tin sau khi nối lại', 2000),
          ),
        );
        await settle(tester);

        // then
        expect(find.textContaining('tin sau khi nối lại'), findsOneWidget);
        await drainTimers(tester);
      },
    );
  });

  // Cột "Thông tin hội thoại" chỉ hiện khi activePeer khác null — mất giá trị
  // này là bấm nút thông tin không ra gì cho tới khi đổi hội thoại.
  group('Giữ peer cho cột Thông tin hội thoại', () {
    testWidgets(
      'activePeer bị xoá sau lưng màn chat đang mở → màn chat tự đặt lại',
      (tester) async {
        // given
        final (repo: _, centrifugo: _, :container) = arrange();
        await tester.pumpWidget(chatApp(container));
        await settle(tester);

        // when
        container.read(activePeerStateProvider.notifier).state = null;
        await tester.pump();

        // then
        final activePeer = container.read(activePeerStateProvider);
        expect(activePeer?.peerId, _peerId);
        expect(activePeer?.conversationId, 'c_$_peerId');
        await drainTimers(tester);
      },
    );

    testWidgets(
      'Màn chat bị dựng lại → dispose của bản cũ không xoá peer của bản mới',
      (tester) async {
        // given
        final (repo: _, centrifugo: _, :container) = arrange();
        await tester.pumpWidget(
          chatApp(container, screenKey: const ValueKey('lần-1')),
        );
        await settle(tester);

        // when
        await tester.pumpWidget(
          chatApp(container, screenKey: const ValueKey('lần-2')),
        );
        await settle(tester);

        // then
        expect(container.read(activePeerStateProvider)?.peerId, _peerId);
        await drainTimers(tester);
      },
    );

    testWidgets('Rời màn chat → activePeer về null (cột thông tin ẩn)', (
      tester,
    ) async {
      // given
      final (repo: _, centrifugo: _, :container) = arrange();
      await tester.pumpWidget(chatApp(container));
      await settle(tester);

      // when
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: SizedBox(),
          ),
        ),
      );
      await tester.pump();

      // then
      expect(container.read(activePeerStateProvider), isNull);
      await drainTimers(tester);
    });
  });

  group('Tự nạp bù khi realtime có khoảng hở', () {
    testWidgets(
      'Realtime mất rồi nối lại → nạp trang mới nhất, tin lọt trong lúc mất hiện ra',
      (tester) async {
        // given
        final (:repo, :centrifugo, :container) = arrange();
        await tester.pumpWidget(chatApp(container));
        await settle(tester);

        // when — mất kết nối, trong lúc đó có tin mới trên server
        centrifugo.emitState(CentrifugoState.disconnected);
        await settle(tester);
        repo.serverMessages.add(_peerMessage('msg_missed', 'tin bị lọt', 2000));
        centrifugo.emitState(CentrifugoState.connected);
        await settle(tester);

        // then
        expect(repo.latestPageRequests, 2);
        expect(find.textContaining('tin bị lọt'), findsOneWidget);
        await drainTimers(tester);
      },
    );

    testWidgets(
      'App quay lại foreground → nạp bù; focus lại liền ngay sau đó → không gọi thêm',
      (tester) async {
        // given
        final (:repo, centrifugo: _, :container) = arrange();
        await tester.pumpWidget(chatApp(container));
        await settle(tester);
        final focusTracker = container.read(focusTrackerProvider.notifier);

        // when — rời app rồi quay lại
        focusTracker.setDesktopFocused(false);
        repo.serverMessages.add(
          _peerMessage('msg_missed', 'tin lúc chạy nền', 2000),
        );
        focusTracker.setDesktopFocused(true);
        await settle(tester);

        // then
        expect(repo.latestPageRequests, 2);
        expect(find.textContaining('tin lúc chạy nền'), findsOneWidget);

        // when — chuyển cửa sổ qua lại liên tục (desktop)
        focusTracker.setDesktopFocused(false);
        focusTracker.setDesktopFocused(true);
        await settle(tester);

        // then — trong khoảng giãn cách nên không có request mới
        expect(repo.latestPageRequests, 2);
        await drainTimers(tester);
      },
    );
  });

  /// Spec 013 FR-033 — panel mở cạnh khung chat phải thấy ngay ảnh/tệp/link
  /// vừa tới, không phải đóng rồi mở lại panel.
  group('Panel Thông tin hội thoại nạp lại khi có nội dung mới', () {
    const conversationId = 'c_$_peerId';

    /// Giữ provider của panel sống như khi panel đang mở cạnh khung chat.
    void keepInfoPanelOpen(ProviderContainer container) {
      final infoSub = container.listen(
        conversationInfoProvider(conversationId),
        (_, _) {},
      );
      final filesSub = container.listen(
        conversationFilesProvider(conversationId),
        (_, _) {},
      );
      addTearDown(infoSub.close);
      addTearDown(filesSub.close);
    }

    testWidgets('Tin tệp mới tới → panel nạp lại số đếm và kho tệp', (
      tester,
    ) async {
      // given
      final (:repo, :centrifugo, :container) = arrange();
      await tester.pumpWidget(chatApp(container));
      await settle(tester);
      keepInfoPanelOpen(container);
      await settle(tester);
      final infoFetchesBefore = repo.infoFetches;
      final fileFetchesBefore = repo.fileFetches;

      // when
      centrifugo.emit(
        ChatMessageEvent(
          ChatMessage(
            id: 'msg_file',
            from: _peerId,
            to: 'u_me',
            text: '',
            ts: 2000,
            contentType: 'file',
            attachment: const Attachment(
              url: 'http://storage/bao-cao.pdf',
              mime: 'application/pdf',
              size: 1024,
              name: 'bao-cao.pdf',
            ),
          ),
        ),
      );
      await settle(tester);

      // then
      expect(
        repo.infoFetches,
        greaterThan(infoFetchesBefore),
        reason: 'số đếm tệp trên panel phải tăng ngay',
      );
      expect(repo.fileFetches, greaterThan(fileFetchesBefore));
      await drainTimers(tester);
    });

    testWidgets('Tin chữ thường tới → panel không gọi lại server', (
      tester,
    ) async {
      // given
      final (:repo, :centrifugo, :container) = arrange();
      await tester.pumpWidget(chatApp(container));
      await settle(tester);
      keepInfoPanelOpen(container);
      await settle(tester);
      final infoFetchesBefore = repo.infoFetches;
      final fileFetchesBefore = repo.fileFetches;

      // when
      centrifugo.emit(
        ChatMessageEvent(_peerMessage('msg_text', 'chào buổi sáng', 2000)),
      );
      await settle(tester);

      // then
      expect(repo.infoFetches, infoFetchesBefore);
      expect(repo.fileFetches, fileFetchesBefore);
      await drainTimers(tester);
    });
  });
}
