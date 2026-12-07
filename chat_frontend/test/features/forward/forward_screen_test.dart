import 'package:chat_frontend/data/bookmark_repository.dart';
import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/media_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/data/models/bookmark_entry.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/forward_request.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/user_repository.dart';
import 'package:chat_frontend/features/forward/forward_screen.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/services/auth_storage.dart';

import '../../helpers/feature013_chat_repo_stubs.dart';

/// Widget test cho US4 — ForwardScreen multi-recipient picker.
class _FakeUserRepo implements UserRepository {
  _FakeUserRepo(this._results);
  final List<UserSummary> _results;
  @override
  Future<List<UserSummary>> search(String q) async => _results;

  @override
  Future<AppUser> fetchUserProfile(String userId) async =>
      throw UnimplementedError();
}

class _FakeChatRepo
    with Feature013ChatRepoStubs
    implements
        MessageRepository,
        ConversationRepository,
        BookmarkRepository,
        MediaRepository,
        RoomRepository {
  ForwardRequest? lastRequest;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();

  @override
  Future<ForwardResponse> forward(ForwardRequest request) async {
    lastRequest = request;
    return ForwardResponse(
      batchId: 'fb_test',
      created: request.recipientUserIds
          .expand(
            (r) => request.messageIds.map(
              (mid) => ForwardedMessageEntry(
                messageId: 'm_new_${r}_$mid',
                recipientUserId: r,
                conversationId: 'c_$r',
                forwardedFromMessageId: mid,
              ),
            ),
          )
          .toList(growable: false),
    );
  }

  @override
  Future<List<ConversationSummary>> listConversations() async => [
    ConversationSummary(
      conversationId: 'c_alice_carol',
      peer: const UserSummary(
        id: 'u_carol',
        username: 'carol',
        displayName: 'Carol Nguyen',
      ),
      lastMessage: LastMessagePreview(
        id: 'm_x',
        text: 'hello',
        ts: DateTime.now().millisecondsSinceEpoch,
        senderIsMe: false,
      ),
    ),
  ];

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
  Future<BookmarkState> setBookmark(String messageId, bool bookmarked) async =>
      throw UnimplementedError();

  @override
  Future<BookmarkListPage> listBookmarks({int? limit, int? before}) async =>
      throw UnimplementedError();
}

void main() {
  ChatMessage msg(String id, String text) => ChatMessage(
    id: id,
    from: 'u_bob',
    to: 'u_alice',
    text: text,
    ts: DateTime.now().millisecondsSinceEpoch,
  );

  Widget wrap(Widget child, _FakeChatRepo chatRepo, _FakeUserRepo userRepo) {
    return ProviderScope(
      overrides: [
        // Có người dùng đang đăng nhập — state gắn theo tài khoản (danh sách
        // hội thoại, thẻ) chỉ dựng khi biết chủ phiên.
        currentAccountIdProvider.overrideWithValue('u_me'),
        messageRepositoryProvider.overrideWithValue(chatRepo),
        conversationRepositoryProvider.overrideWithValue(chatRepo),
        bookmarkRepositoryProvider.overrideWithValue(chatRepo),
        mediaRepositoryProvider.overrideWithValue(chatRepo),
        roomRepositoryProvider.overrideWithValue(chatRepo),
        userRepositoryProvider.overrideWithValue(userRepo),
      ],
      child: MaterialApp(
        // Màn forward đọc chuỗi qua AppLocalizations (nhãn bộ lọc thẻ 028),
        // nên test phải nạp delegate như app thật.
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: child,
      ),
    );
  }

  testWidgets(
    'Render màn forward với 1 hội thoại gần đây + source preview "1 tin nhắn"',
    (tester) async {
      final chatRepo = _FakeChatRepo();
      final userRepo = _FakeUserRepo(const []);
      await tester.pumpWidget(
        wrap(
          ForwardScreen(messages: [msg('m_1', 'hello carol')]),
          chatRepo,
          userRepo,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Chia sẻ'),
        findsNWidgets(2),
      ); // Tiêu đề header và chữ trên nút Chia sẻ
      expect(find.text('Chuyển tiếp tin nhắn'), findsOneWidget);
      expect(find.text('hello carol'), findsOneWidget);
      expect(find.text('Carol Nguyen'), findsOneWidget);
    },
  );

  testWidgets(
    'Tick 1 recipient → nút Gửi enable, count cập nhật; nhấn → gọi forward repo với đúng args',
    (tester) async {
      final chatRepo = _FakeChatRepo();
      final userRepo = _FakeUserRepo(const []);
      await tester.pumpWidget(
        wrap(
          ForwardScreen(messages: [msg('m_1', 'hello')]),
          chatRepo,
          userRepo,
        ),
      );
      await tester.pumpAndSettle();

      // Tap Carol Nguyen row to select
      await tester.tap(find.text('Carol Nguyen'));
      await tester.pumpAndSettle();

      // Nhấn nút Chia sẻ (ElevatedButton)
      final shareButton = find.widgetWithText(ElevatedButton, 'Chia sẻ');
      expect(shareButton, findsOneWidget);
      await tester.tap(shareButton);
      await tester.pumpAndSettle();

      expect(chatRepo.lastRequest, isNotNull);
      expect(chatRepo.lastRequest!.messageIds, ['m_1']);
      expect(chatRepo.lastRequest!.recipientUserIds, ['u_carol']);
      expect(chatRepo.lastRequest!.clientBatchId, isNotEmpty);

      // Cho phép AppToast timer chạy xong để tránh lỗi "Timer is still pending"
      await tester.pump(const Duration(seconds: 3));
    },
  );
}
