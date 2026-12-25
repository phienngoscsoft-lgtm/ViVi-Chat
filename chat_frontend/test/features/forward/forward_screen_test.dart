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
import 'package:chat_frontend/features/chat/widgets/message_bubble_image.dart';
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

  group('Đính kèm mô tả', () {
    ChatMessage captionedImage(String id, String caption) => ChatMessage(
      id: id,
      from: 'u_bob',
      to: 'u_alice',
      text: caption,
      ts: DateTime.now().millisecondsSinceEpoch,
      contentType: 'image',
      attachment: Attachment(
        id: 'att_$id',
        url: 'https://cdn.example.com/$id.jpg',
        mime: 'image/jpeg',
        size: 2048,
        name: '$id.jpg',
        width: 800,
        height: 600,
      ),
    );

    // Ảnh thu nhỏ quay vòng "đang tải" mãi trong môi trường test nên không dùng
    // pumpAndSettle được.
    Future<void> settle(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<_FakeChatRepo> openScreen(
      WidgetTester tester,
      List<ChatMessage> messages,
    ) async {
      final chatRepo = _FakeChatRepo();
      await tester.pumpWidget(
        wrap(
          ForwardScreen(messages: messages),
          chatRepo,
          _FakeUserRepo(const []),
        ),
      );
      await settle(tester);
      return chatRepo;
    }

    Future<void> shareToCarol(WidgetTester tester) async {
      await tester.tap(find.text('Carol Nguyen'));
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Chia sẻ'));
      await settle(tester);
      // Chờ AppToast tự tắt để không còn timer treo.
      await tester.pump(const Duration(seconds: 3));
    }

    testWidgets(
      'ảnh kèm chữ → hiện ảnh thu nhỏ, chữ gốc và công tắc đang bật',
      (tester) async {
        await openScreen(tester, [captionedImage('m_1', 'Bảng giá mới')]);

        expect(find.byType(MessageBubbleImage), findsOneWidget);
        expect(find.text('Chia sẻ hình ảnh'), findsOneWidget);
        expect(find.text('Bảng giá mới'), findsOneWidget);
        expect(find.text('Đính kèm mô tả'), findsOneWidget);
        expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      },
    );

    testWidgets('để nguyên công tắc → gửi kèm mô tả', (tester) async {
      final chatRepo = await openScreen(tester, [
        captionedImage('m_1', 'Bảng giá mới'),
      ]);

      await shareToCarol(tester);

      expect(chatRepo.lastRequest!.includeCaption, isTrue);
      expect(chatRepo.lastRequest!.toJson()['includeCaption'], isTrue);
    });

    testWidgets(
      'tắt công tắc → chữ biến khỏi khung xem trước và không gửi kèm',
      (tester) async {
        final chatRepo = await openScreen(tester, [
          captionedImage('m_1', 'Bảng giá mới'),
        ]);

        await tester.tap(find.text('Đính kèm mô tả'));
        await settle(tester);
        expect(find.text('Bảng giá mới'), findsNothing);
        expect(find.byType(MessageBubbleImage), findsOneWidget);

        await shareToCarol(tester);
        expect(chatRepo.lastRequest!.includeCaption, isFalse);
        expect(chatRepo.lastRequest!.toJson()['includeCaption'], isFalse);
      },
    );

    testWidgets('chạm thẳng vào nút gạt cũng tắt được (không bị đảo hai lần)', (
      tester,
    ) async {
      await openScreen(tester, [captionedImage('m_1', 'Bảng giá mới')]);

      await tester.tap(find.byType(Switch));
      await settle(tester);

      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    });

    testWidgets('ảnh không có chữ → không hiện công tắc', (tester) async {
      await openScreen(tester, [captionedImage('m_1', '')]);

      expect(find.text('Chia sẻ hình ảnh'), findsOneWidget);
      expect(find.text('Đính kèm mô tả'), findsNothing);
    });

    testWidgets('tin chỉ có chữ → không hiện công tắc lẫn ảnh thu nhỏ', (
      tester,
    ) async {
      await openScreen(tester, [msg('m_1', 'hello carol')]);

      expect(find.text('hello carol'), findsOneWidget);
      expect(find.text('Đính kèm mô tả'), findsNothing);
      expect(find.byType(MessageBubbleImage), findsNothing);
    });

    testWidgets('cụm nhiều ảnh, chữ ở ảnh đầu → đếm số ảnh, chỉ hiện chữ gốc', (
      tester,
    ) async {
      await openScreen(tester, [
        captionedImage('m_1', 'Bảng giá mới'),
        captionedImage('m_2', ''),
        captionedImage('m_3', ''),
      ]);

      expect(find.text('Chia sẻ 3 hình ảnh'), findsOneWidget);
      expect(find.text('Bảng giá mới'), findsOneWidget);
      expect(find.byType(MessageBubbleImage), findsOneWidget);
    });

    testWidgets(
      'điện thoại nhỏ mở bàn phím → tạm ẩn khung xem trước, không tràn, giữ ô đang gõ và lựa chọn',
      (tester) async {
        // Font của môi trường test rộng gấp đôi font thật nên màn phải rộng hơn
        // điện thoại thật; thứ cần kiểm ở đây là chiều cao.
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(500, 640);
        addTearDown(tester.view.reset);
        await openScreen(tester, [captionedImage('m_1', 'Bảng giá mới')]);
        await tester.tap(find.text('Đính kèm mô tả'));
        await tester.enterText(find.byType(TextField).last, 'xem giúp em');

        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        await settle(tester);

        expect(tester.takeException(), isNull);
        expect(find.text('Đính kèm mô tả'), findsNothing);
        expect(find.text('Carol Nguyen'), findsOneWidget);
        expect(find.text('xem giúp em'), findsOneWidget);
        expect(tester.testTextInput.isVisible, isTrue);

        tester.view.viewInsets = FakeViewPadding.zero;
        await settle(tester);

        expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      },
    );
  });
}
