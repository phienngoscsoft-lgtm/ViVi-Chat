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
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/feature013_chat_repo_stubs.dart';

/// Panel trích dẫn của tin trả lời trong khung chat thật.
///
/// Hai hành vi dễ gãy mà widget test riêng của [MessageBubble] không phủ được:
/// trích dẫn một tin KHÔNG có text (file/ảnh) phải mô tả được tin đó, và chạm
/// vào trích dẫn phải phủ dải sáng lên tin gốc chứ không chỉ cuộn tới.
const _fileMessageId = 'msg_file';
const _replyMessageId = 'msg_reply';
const _fileName = 'bao-cao-quy-3.pdf';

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
    return DmHistoryPage(
      items: [
        ChatMessage(
          id: _fileMessageId,
          from: 'u_alice',
          to: peerId,
          text: '',
          ts: 1000,
          contentType: 'file',
          attachment: const Attachment(
            url: 'https://cdn.example.com/bao-cao.pdf',
            mime: 'application/pdf',
            size: 20480,
            name: _fileName,
          ),
        ),
        ChatMessage(
          id: _replyMessageId,
          from: peerId,
          to: 'u_alice',
          text: 'đã nhận file nhé',
          ts: 2000,
          // Snippet rỗng = tin gửi trước khi server biết mô tả tin không-có-text.
          replyTo: const ReplyToRef(
            messageId: _fileMessageId,
            snippet: '',
            senderName: 'Alice',
          ),
        ),
      ],
      nextBefore: null,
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

  Widget chatApp(ProviderContainer container) => UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: const ChatScreen(peerId: 'u_bob', peerDisplayName: 'Bob'),
    ),
  );

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }

  /// Gỡ khung chat khỏi cây widget rồi để các timer treo (VisibilityDetector,
  /// mốc đã đọc, dải sáng) chạy nốt — timer còn chờ lúc test kết thúc bị coi là
  /// lỗi.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  /// Bubble của tin [messageId] đang được phủ dải sáng hay không.
  bool isHighlighted(WidgetTester tester, String messageId) {
    final bubble = tester.widget<MessageBubble>(
      find.byWidgetPredicate(
        (widget) => widget is MessageBubble && widget.messageId == messageId,
      ),
    );
    return bubble.isHighlighted;
  }

  testWidgets(
    'Trả lời một tin file mà server chưa kèm mô tả → trích dẫn hiện nhãn + tên file',
    (tester) async {
      // given / when
      final repo = _FakeChatRepository();
      final container = containerWith(repo);
      addTearDown(container.dispose);
      await tester.pumpWidget(chatApp(container));
      await settle(tester);

      // then — trích dẫn nói rõ tin gốc là gì, không phải một khối trống
      expect(find.text('[Tài liệu] $_fileName'), findsOneWidget);

      await unmount(tester);
    },
  );

  testWidgets('Chạm trích dẫn → tin gốc được phủ dải sáng', (tester) async {
    // given
    final repo = _FakeChatRepository();
    final container = containerWith(repo);
    addTearDown(container.dispose);
    await tester.pumpWidget(chatApp(container));
    await settle(tester);
    expect(isHighlighted(tester, _fileMessageId), isFalse);

    // when — chạm vào panel trích dẫn trong bubble trả lời
    await tester.tap(find.text('[Tài liệu] $_fileName'));
    // Dải sáng chỉ bật SAU khi cuộn tới nơi, và tự tắt sau 2s — đo trong khoảng
    // đó, đừng pump quá tay.
    for (int frame = 0; frame < 30; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    // then
    expect(isHighlighted(tester, _fileMessageId), isTrue);

    // và dải sáng tự tắt sau ~2s để không đọng lại trên khung chat
    await tester.pump(const Duration(seconds: 3));
    expect(isHighlighted(tester, _fileMessageId), isFalse);

    await unmount(tester);
  });
}
