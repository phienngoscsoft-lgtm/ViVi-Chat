import 'package:chat_frontend/core/theme/app_icons.dart';
import 'package:chat_frontend/data/appointment_repository.dart';
import 'package:chat_frontend/data/bookmark_repository.dart';
import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/media_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/data/models/bookmark_entry.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/forward_request.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/chat/chat_screen.dart';
import 'package:chat_frontend/features/chat/widgets/avatar_with_presence.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/feature013_chat_repo_stubs.dart';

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
      peerLastReadMessageId: 'msg_2',
      peerLastReadMessageTs: 1000,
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
          id: 'msg_1',
          from: 'u_alice',
          to: 'u_bob',
          text: 'Hello Bob',
          ts: 500,
        ),
        ChatMessage(
          id: 'msg_2',
          from: 'u_alice',
          to: 'u_bob',
          text: 'Are you there?',
          ts: 1000,
        ),
        ChatMessage(
          id: 'msg_3',
          from: 'u_alice',
          to: 'u_bob',
          text: 'Unread message',
          ts: 1500,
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

  testWidgets(
    'ChatScreen DM - Khởi tạo từ getConversationInfoByPeer gán đúng _membersReadPositions cho peer',
    (tester) async {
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
            centrifugoServiceProvider.overrideWithValue(
              _FakeCentrifugoService(),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('vi'),
            home: ChatScreen(peerId: 'u_bob', peerDisplayName: 'Bob'),
          ),
        ),
      );

      // Chờ bootstrap + history loaded
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Are you there?'), findsOneWidget);
      expect(find.text('Unread message'), findsOneWidget);

      final avatarReceiptFinder = find.byWidgetPredicate(
        (widget) => widget is AvatarWithPresence && widget.size == 14,
      );
      // DM kiểu Viber: đã xem hiện bằng ✓✓ cạnh giờ, không còn ảnh nhỏ của Bob
      // dưới tin.
      expect(avatarReceiptFinder, findsNothing);
      expect(find.byIcon(AppIcons.seenTicks), findsWidgets);
    },
  );
}
