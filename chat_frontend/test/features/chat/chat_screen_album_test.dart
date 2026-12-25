import 'dart:async';

import 'package:chat_frontend/core/theme/app_icons.dart';
import 'package:chat_frontend/data/appointment_repository.dart';
import 'package:chat_frontend/data/bookmark_repository.dart';
import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/media_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/data/models/pin.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/outbox/outbox_blob_store.dart';
import 'package:chat_frontend/data/outbox/outbox_entry.dart';
import 'package:chat_frontend/data/outbox/outbox_store.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/features/chat/chat_screen.dart';
import 'package:chat_frontend/features/chat/outbox/message_outbox.dart';
import 'package:chat_frontend/features/chat/outbox/outbox_dispatcher.dart';
import 'package:chat_frontend/features/chat/outbox/unsent_message_actions.dart';
import 'package:chat_frontend/features/chat/widgets/message_album_grid.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_image.dart';
import 'package:chat_frontend/features/chat/widgets/message_mark_icons.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:chat_frontend/services/local_cache_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/feature013_chat_repo_stubs.dart';

/// Gửi nhiều ảnh kèm một lời nhắn, nhìn từ khung chat thật: server trả mỗi ảnh
/// một tin, lời nhắn nằm ở tin đầu — người đọc phải thấy lời nhắn ở trên rồi tới
/// MỘT lưới đủ ảnh (như Zalo), không phải ảnh đầu dính với chữ còn các ảnh khác
/// rơi xuống dưới.
const _caption = 'Ảnh nghiệm thu sáng nay';
const _imageCount = 3;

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
    this.caption = _caption,
    this.replyTo,
    this.imageCount = _imageCount,
    this.isFirstImageMarked = false,
    this.peerReadTs,
  });

  /// Người nhận đã xem tới mốc này; `null` = chưa xem gì.
  final int? peerReadTs;

  /// Số ảnh đã có sẵn trong lịch sử.
  final int imageCount;

  /// Ảnh đầu tiên (ảnh mang lời nhắn) đã được ghim và đánh dấu từ trước.
  final bool isFirstImageMarked;

  /// Lời nhắn và trích dẫn mà ảnh đầu tiên mang theo.
  final String caption;
  final ReplyToRef? replyTo;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();

  @override
  Future<ConversationInfo> getConversationInfoByPeer(String peerId) async {
    return ConversationInfo(
      conversationId: 'c_$peerId',
      type: 'dm',
      peer: UserSummary(id: peerId, username: peerId, displayName: peerId),
      peerLastReadMessageId: peerReadTs == null ? null : 'img0',
      peerLastReadMessageTs: peerReadTs,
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
        for (int i = 0; i < imageCount; i++)
          ChatMessage(
            id: 'img$i',
            from: 'u_alice',
            to: peerId,
            text: i == 0 ? caption : '',
            replyTo: i == 0 ? replyTo : null,
            ts: 1000 + i,
            isBookmarked: i == 0 && isFirstImageMarked,
            contentType: 'image',
            attachment: Attachment(
              url: 'https://cdn.example.com/$i.png',
              mime: 'image/png',
              size: 1024,
              width: 800,
              height: 600,
            ),
          ),
      ],
      nextBefore: null,
      hasMore: false,
    );
  }

  @override
  Future<List<PinnedMessage>> listPinsDm(String peerId) async {
    // Mạng thật luôn về sau khung hình đầu. Trả ngay lập tức thì trạng thái ghim
    // được nạp lúc chưa widget nào lắng nghe và bị autoDispose xoá mất.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return [
      if (isFirstImageMarked)
        PinnedMessage(
          pinnedBy: 'u_alice',
          pinnedAt: 2000,
          message: ChatMessage(
            id: 'img0',
            from: 'u_alice',
            to: peerId,
            text: caption,
            ts: 1000,
            contentType: 'image',
          ),
        ),
    ];
  }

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

class _MemoryOutboxStorage extends OutboxStorage {
  _MemoryOutboxStorage() : super(LocalCacheService(useFallback: true));

  @override
  Future<OutboxAccountStores> openForAccount(String accountId) async =>
      OutboxAccountStores(
        accountId: accountId,
        entries: InMemoryOutboxStore(),
        blobs: OutboxBlobStore.inMemory(),
      );
}

/// Mỗi lần gửi treo tới khi test cho qua, để nhìn được khung chat giữa chừng.
class _GatedDispatcher implements OutboxDispatcher {
  final List<Completer<void>> gates = [];

  @override
  Future<ChatMessage> send(
    OutboxEntry entry, {
    required OutboxBlobStore blobs,
    required Future<void> Function(Attachment uploaded) onAttachmentReady,
    required void Function(double progress) onUploadProgress,
  }) async {
    final gate = Completer<void>();
    gates.add(gate);
    await gate.future;
    final file = entry.payload.pendingFile!;
    return ChatMessage(
      id: 'server_${gates.length}',
      clientMessageId: entry.clientMessageId,
      from: 'u_alice',
      to: entry.target.conversationId,
      text: entry.payload.text,
      ts: entry.createdAt,
      contentType: 'image',
      attachment: Attachment(
        id: 'att_${gates.length}',
        url: 'https://cdn.example.com/${gates.length}.png',
        mime: file.mime,
        size: file.size,
        width: file.width,
        height: file.height,
      ),
    );
  }

  @override
  Future<void> afterDelivered(OutboxEntry entry, ChatMessage delivered) async {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  ProviderContainer containerWith(
    _FakeChatRepository repo, {
    List<Override> extraOverrides = const [],
  }) => ProviderContainer(
    overrides: [
      ...extraOverrides,
      // Phiên đã đăng nhập sẵn: để mặc định thì mã tài khoản đi từ null
      // sang 'u_alice' giữa chừng và notifier theo phiên bị dựng lại.
      currentAccountIdProvider.overrideWithValue('u_alice'),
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

  Future<ProviderContainer> openChat(
    WidgetTester tester,
    _FakeChatRepository repo, {
    List<Override> extraOverrides = const [],
  }) async {
    // Lưới ảnh ngang cao hơn màn test mặc định (600px): phần chữ phía trên bị
    // cuộn khuất và không được dựng.
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = containerWith(repo, extraOverrides: extraOverrides);
    addTearDown(container.dispose);
    await tester.pumpWidget(chatApp(container));
    await settle(tester);
    return container;
  }

  final grid = find.byType(MessageAlbumGrid);

  void expectGridHoldsAllImages() {
    expect(grid, findsOneWidget);
    expect(
      find.descendant(of: grid, matching: find.byType(MessageBubbleImage)),
      findsNWidgets(3),
    );
    expect(find.byType(MessageBubbleImage), findsNWidgets(3));
  }

  testWidgets('3 ảnh kèm lời nhắn → chữ ở trên, lưới đủ 3 ảnh ngay dưới', (
    tester,
  ) async {
    await openChat(tester, _FakeChatRepository());

    expectGridHoldsAllImages();
    final caption = find.textContaining(_caption, findRichText: true);
    expect(caption, findsOneWidget);
    expect(find.descendant(of: grid, matching: caption), findsNothing);
    expect(
      tester.getRect(caption).bottom,
      lessThanOrEqualTo(tester.getRect(grid).top),
    );

    await unmount(tester);
  });

  testWidgets('Cụm ảnh kèm chữ chưa ai xem → một dấu ✓ duy nhất, ở lưới ảnh', (
    tester,
  ) async {
    await openChat(tester, _FakeChatRepository());

    expect(find.byIcon(AppIcons.sentTick), findsOneWidget);
    expect(find.byIcon(AppIcons.seenTicks), findsNothing);
    expect(
      tester.getRect(find.byIcon(AppIcons.sentTick)).top,
      greaterThanOrEqualTo(tester.getRect(grid).bottom),
    );

    await unmount(tester);
  });

  testWidgets('Người nhận đã xem tới ảnh cuối → cụm ảnh hiện ✓✓', (
    tester,
  ) async {
    await openChat(tester, _FakeChatRepository(peerReadTs: 1000 + _imageCount));

    expect(find.byIcon(AppIcons.seenTicks), findsOneWidget);
    expect(find.byIcon(AppIcons.sentTick), findsNothing);

    await unmount(tester);
  });

  testWidgets('3 ảnh gửi kèm trả lời → trích dẫn và chữ ở trên, lưới ở dưới', (
    tester,
  ) async {
    await openChat(
      tester,
      _FakeChatRepository(
        replyTo: const ReplyToRef(
          messageId: 'goc',
          senderName: 'Bob',
          snippet: 'Gửi ảnh cho mình nhé',
        ),
      ),
    );

    expectGridHoldsAllImages();
    final quote = find.textContaining('Gửi ảnh cho mình', findRichText: true);
    final caption = find.textContaining(_caption, findRichText: true);
    expect(quote, findsOneWidget);
    expect(
      tester.getRect(quote).bottom,
      lessThanOrEqualTo(tester.getRect(caption).top),
    );
    expect(
      tester.getRect(caption).bottom,
      lessThanOrEqualTo(tester.getRect(grid).top),
    );

    await unmount(tester);
  });

  testWidgets('Ảnh kèm chữ đã ghim và đánh dấu → dấu hiện trên đúng ô ảnh đó', (
    tester,
  ) async {
    await openChat(tester, _FakeChatRepository(isFirstImageMarked: true));

    expectGridHoldsAllImages();
    final marks = find.byType(MessageMarkIcons);
    expect(marks, findsOneWidget, reason: 'không nhân đôi ở bong bóng chữ');
    expect(
      find.descendant(of: marks, matching: find.byIcon(Icons.push_pin)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: marks, matching: find.byIcon(Icons.star)),
      findsOneWidget,
    );
    final firstTile = tester.getRect(
      find.byKey(const ValueKey('album_tile_img0')),
    );
    expect(firstTile.contains(tester.getCenter(marks)), isTrue);

    await unmount(tester);
  });

  testWidgets('3 ảnh không kèm chữ → chỉ có lưới, không có bong bóng trống', (
    tester,
  ) async {
    await openChat(tester, _FakeChatRepository(caption: ''));

    expectGridHoldsAllImages();
    expect(find.byType(MessageBubble), findsOneWidget);

    await unmount(tester);
  });

  group('Trong lúc ảnh còn đang tải lên', () {
    final uploadingTiles = find.descendant(
      of: grid,
      matching: find.byType(PendingAttachmentPreview),
    );
    final sentTiles = find.descendant(
      of: grid,
      matching: find.byType(MessageBubbleImage),
    );

    Future<_GatedDispatcher> openChatAndSendImages(
      WidgetTester tester, {
      String caption = '',
    }) async {
      final dispatcher = _GatedDispatcher();
      final container = await openChat(
        tester,
        _FakeChatRepository(imageCount: 0),
        extraOverrides: [
          outboxStorageProvider.overrideWithValue(_MemoryOutboxStorage()),
          outboxDispatcherProvider.overrideWithValue(dispatcher),
          outboxRetryTriggersProvider.overrideWithValue(const Stream.empty()),
        ],
      );
      final landscape = img.encodePng(img.Image(width: 80, height: 60));
      for (var i = 0; i < _imageCount; i++) {
        await container
            .read(messageOutboxProvider.notifier)
            .enqueue(
              OutboxDraft(
                target: const OutboxTarget(OutboxTargetKind.dm, 'u_bob'),
                chatId: 'c_u_bob',
                payload: OutboxPayload(text: i == 0 ? caption : ''),
                file: PendingFileDraft(
                  name: '$i.png',
                  mime: 'image/png',
                  bytes: landscape,
                ),
              ),
            );
      }
      await settle(tester);
      return dispatcher;
    }

    testWidgets('Đang gửi 3 ảnh → đã là MỘT lưới, "Đang gửi…" hiện một lần', (
      tester,
    ) async {
      await openChatAndSendImages(tester);

      expect(grid, findsOneWidget);
      expect(uploadingTiles, findsNWidgets(_imageCount));
      expect(find.byType(PendingAttachmentPreview), findsNWidgets(_imageCount));
      expect(find.text('Đang gửi...'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('Từng ảnh gửi xong → lưới giữ nguyên kích thước', (
      tester,
    ) async {
      final dispatcher = await openChatAndSendImages(tester);
      final sizeWhileSending = tester.getSize(grid);

      dispatcher.gates.last.complete();
      await settle(tester);

      expect(sentTiles, findsOneWidget);
      expect(uploadingTiles, findsNWidgets(_imageCount - 1));
      expect(tester.getSize(grid), sizeWhileSending);

      for (var i = 1; i < _imageCount; i++) {
        dispatcher.gates.last.complete();
        await settle(tester);
      }

      expect(sentTiles, findsNWidgets(_imageCount));
      expect(uploadingTiles, findsNothing);
      expect(tester.getSize(grid), sizeWhileSending);
      expect(find.text('Đang gửi...'), findsNothing);
      await unmount(tester);
    });

    testWidgets('Có lời nhắn → chữ đứng trên lưới ngay lúc đang gửi', (
      tester,
    ) async {
      await openChatAndSendImages(tester, caption: _caption);

      final caption = find.textContaining(_caption, findRichText: true);
      expect(caption, findsOneWidget);
      expect(
        tester.getRect(caption).bottom,
        lessThanOrEqualTo(tester.getRect(grid).top),
      );
      expect(uploadingTiles, findsNWidgets(_imageCount));
      expect(find.text('Đang gửi...'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('Nhấn giữ ảnh đang gửi → chỉ cho huỷ gửi', (tester) async {
      await openChatAndSendImages(tester);

      await tester.longPress(uploadingTiles.first);
      await tester.pump(const Duration(milliseconds: 500));

      final l10n = AppLocalizations.of(tester.element(grid))!;
      expect(find.text(l10n.unsentCancelSend), findsOneWidget);
      await unmount(tester);
    });
  });
}
