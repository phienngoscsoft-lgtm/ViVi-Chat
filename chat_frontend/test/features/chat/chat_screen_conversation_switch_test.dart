import 'package:chat_frontend/data/appointment_repository.dart';
import 'package:chat_frontend/data/bookmark_repository.dart';
import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/media_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/outbox/outbox_entry.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/features/chat/chat_screen.dart';
import 'package:chat_frontend/features/chat/outbox/message_outbox.dart';
import 'package:chat_frontend/features/chat/widgets/draft_attachments_preview.dart';
import 'package:chat_frontend/features/chat/widgets/message_composer.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:chat_frontend/services/clipboard_service.dart';
import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/feature013_chat_repo_stubs.dart';

/// Màn chat thật khi người dùng đổi hội thoại ở bố cục rộng (máy tính).
///
/// Ở bố cục rộng, bấm sang hội thoại khác KHÔNG dựng lại màn chat — router chỉ
/// đổi `peerId` trên cùng một `ChatScreen` (khoá trang là mẫu `/chat/:peerId`).
/// Ba lỗi từng sinh ra từ đó:
///  - khung soạn được giữ nguyên nên chữ soạn cho người này nằm sẵn trong ô
///    soạn của người khác, bấm Enter là gửi nhầm;
///  - bấm thông báo mở một hội thoại chồng lên (push) rồi bấm danh sách (go):
///    ảnh dán bị giao cho khung soạn đã đóng, mất im lặng tới khi tắt app;
///  - tin còn bước chờ trước khi gửi (tin thoại đang tải lên, tệp đang đọc) bị
///    gửi vào hội thoại đang mở lúc xong việc chứ không phải hội thoại lúc
///    người dùng thao tác.
///
/// Ảnh PNG 1×1 hợp lệ — dải đính kèm giải mã bytes thật để vẽ ô xem trước.
final _screenshotPng = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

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
    return const DmHistoryPage(items: [], nextBefore: null, hasMore: false);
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

/// Hàng đợi gửi chỉ ghi lại tin được xếp vào — đủ để biết tin đi về hội thoại
/// nào mà không cần kho lưu hay mạng.
class _RecordingOutbox extends MessageOutbox {
  final List<OutboxDraft> queuedDrafts = [];

  @override
  OutboxSnapshot build() => const OutboxSnapshot();

  @override
  Future<OutboxEntry> enqueue(OutboxDraft draft) async {
    queuedDrafts.add(draft);
    return OutboxEntry(
      clientMessageId: 'client_${queuedDrafts.length}',
      accountId: 'u_alice',
      target: draft.target,
      chatId: draft.chatId,
      sequence: queuedDrafts.length,
      createdAt: 0,
      windowStartedAt: 0,
      payload: draft.payload,
    );
  }
}

/// Tệp thả vào khung chat mà nội dung chỉ đọc xong khi test cho phép — để
/// chen được thao tác đổi hội thoại vào giữa lúc tệp còn đang đọc.
class _SlowlyReadFile extends XFile {
  _SlowlyReadFile(this._content) : super('bao-gia.pdf');

  final Completer<Uint8List> _content;

  @override
  String get name => 'bao-gia.pdf';

  @override
  Future<Uint8List> readAsBytes() => _content.future;
}

void main() {
  const an = 'u_an';
  const binh = 'u_binh';
  const draftForAn = 'chỉ gửi cho An';

  late ValueNotifier<String> openPeerId;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    openPeerId = ValueNotifier(an);
  });

  tearDown(() => openPeerId.dispose());

  ProviderContainer containerWith(
    _FakeChatRepository repo, {
    MessageOutbox? outbox,
  }) => ProviderContainer(
    overrides: [
      if (outbox != null) messageOutboxProvider.overrideWith(() => outbox),
      // Phiên đã đăng nhập sẵn: để mặc định thì mã tài khoản đi từ null sang
      // 'u_alice' giữa chừng và các notifier theo phiên bị dựng lại.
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

  /// Một `ChatScreen` duy nhất, đổi `peerId` tại chỗ — đúng cách router làm khi
  /// người dùng bấm hội thoại khác ở danh sách bên trái trên máy tính.
  Future<void> pumpDesktopChat(
    WidgetTester tester, {
    MessageOutbox? outbox,
  }) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final container = containerWith(_FakeChatRepository(), outbox: outbox);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: ValueListenableBuilder<String>(
            valueListenable: openPeerId,
            builder: (_, peerId, _) =>
                ChatScreen(peerId: peerId, peerDisplayName: peerId),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Finder composerField() => find.descendant(
    of: find.byType(MessageComposer),
    matching: find.byType(TextField),
  );

  String composerText(WidgetTester tester) =>
      tester.widget<TextField>(composerField()).controller!.text;

  Future<void> switchTo(WidgetTester tester, String peerId) async {
    openPeerId.value = peerId;
    await settle(tester);
  }

  group('Nháp khi đổi hội thoại ở bố cục rộng', () {
    testWidgets(
      'Đang soạn cho An rồi bấm sang Bình → khung soạn của Bình trống',
      (tester) async {
        // given
        await pumpDesktopChat(tester);
        await tester.enterText(composerField(), draftForAn);
        await tester.pump();

        // when
        await switchTo(tester, binh);

        // then
        expect(
          composerText(tester),
          isEmpty,
          reason: 'Chữ soạn cho An nằm trong ô soạn của Bình là gửi nhầm người',
        );

        await unmount(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    testWidgets(
      'Bấm sang Bình rồi quay lại An → nháp của An còn nguyên',
      (tester) async {
        // given
        await pumpDesktopChat(tester);
        await tester.enterText(composerField(), draftForAn);
        await tester.pump();
        await switchTo(tester, binh);

        // when
        await switchTo(tester, an);

        // then
        expect(composerText(tester), draftForAn);

        await unmount(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  });

  group(
    'Tin còn bước chờ trước khi gửi, người dùng đổi hội thoại giữa chừng',
    () {
      // So theo khoá hàng gửi ("loại:id") để khi lệch, thông báo lỗi nói rõ tin đã
      // đi về hội thoại nào.
      final queueOfAn = const OutboxTarget(
        OutboxTargetKind.dm,
        an,
      ).conversationKey;
      late _RecordingOutbox outbox;

      setUp(() => outbox = _RecordingOutbox());

      testWidgets(
        'Tin thoại ghi cho An, tải lên xong khi đã sang Bình → vẫn gửi cho An',
        (tester) async {
          // given — khung soạn của An giữ callback gửi tin thoại; nó chỉ được
          // gọi sau khi bản ghi tải lên xong
          await pumpDesktopChat(tester, outbox: outbox);
          final sendVoiceRecordedForAn = tester
              .widget<MessageComposer>(find.byType(MessageComposer))
              .onSendVoice!;

          // when — người dùng sang Bình trong lúc bản ghi còn đang tải lên
          await switchTo(tester, binh);
          await sendVoiceRecordedForAn(
            const Attachment(
              url: 'https://cdn.example.com/voice.m4a',
              mime: 'audio/mp4',
              size: 2048,
              name: 'voice.m4a',
            ),
          );

          // then
          expect(outbox.queuedDrafts.single.target.conversationKey, queueOfAn);
          expect(outbox.queuedDrafts.single.chatId, an);

          await unmount(tester);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.windows),
      );

      testWidgets(
        'Thả tệp vào An, tệp đọc xong khi đã sang Bình → vẫn gửi cho An',
        (tester) async {
          // given — tệp được thả vào khung chat của An và còn đang đọc
          await pumpDesktopChat(tester, outbox: outbox);
          final fileContent = Completer<Uint8List>();
          final dropTarget = tester.widget<DropTarget>(find.byType(DropTarget));
          dropTarget.onDragDone!(
            DropDoneDetails(
              files: [_SlowlyReadFile(fileContent)],
              localPosition: Offset.zero,
              globalPosition: Offset.zero,
            ),
          );
          await tester.pump();

          // when — người dùng sang Bình rồi tệp mới đọc xong
          await switchTo(tester, binh);
          fileContent.complete(Uint8List.fromList([1, 2, 3]));
          await tester.pump();
          await tester.pump();

          // then
          expect(outbox.queuedDrafts.single.target.conversationKey, queueOfAn);
          expect(outbox.queuedDrafts.single.file!.name, 'bao-gia.pdf');

          await unmount(tester);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.windows),
      );
    },
  );

  group('Dán ảnh sau khi bấm thông báo mở hội thoại khác', () {
    const pasteboardChannel = MethodChannel('pasteboard');

    /// Router sao y cấu trúc thật ở `core/router.dart`: màn chat nằm trong
    /// ShellRoute, trang không hiệu ứng, khoá trang lấy từ `state.pageKey`.
    GoRouter desktopChatRouter() => GoRouter(
      initialLocation: '/chat/$an',
      routes: [
        ShellRoute(
          builder: (_, _, child) => child,
          routes: [
            GoRoute(
              path: '/chat/:peerId',
              pageBuilder: (_, state) {
                final peerId = state.pathParameters['peerId']!;
                return NoTransitionPage(
                  key: state.pageKey,
                  child: ChatScreen(peerId: peerId, peerDisplayName: peerId),
                );
              },
            ),
          ],
        ),
      ],
    );

    Future<GoRouter> pumpDesktopChatWithRouter(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final container = containerWith(_FakeChatRepository());
      addTearDown(container.dispose);
      final router = desktopChatRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
          ),
        ),
      );
      await settle(tester);
      return router;
    }

    /// Clipboard hệ điều hành đang giữ một ảnh chụp màn hình.
    void copyScreenshotToSystemClipboard(WidgetTester tester) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        pasteboardChannel,
        (call) async => call.method == 'image' ? _screenshotPng : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          pasteboardChannel,
          null,
        ),
      );
    }

    Future<void> pressCtrlV(WidgetTester tester) async {
      await tester.tap(composerField());
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    List<ClipboardFile> attachedFiles(WidgetTester tester) => tester
        .widget<DraftAttachmentsPreview>(find.byType(DraftAttachmentsPreview))
        .files;

    testWidgets(
      'Bấm thông báo của Bình rồi bấm lại An ở danh sách → dán ảnh vào An vẫn '
      'nhận',
      (tester) async {
        // given — đang mở An; thông báo của Bình mở chồng lên (push); bấm lại
        // An ở danh sách (go): màn chat và khung soạn của An chưa hề bị huỷ nên
        // không có lần dựng lại nào để "đăng ký lại" nơi nhận tệp dán
        final router = await pumpDesktopChatWithRouter(tester);
        router.push('/chat/$binh');
        await settle(tester);
        router.go('/chat/$an');
        await settle(tester);
        expect(find.byType(ChatScreen), findsOneWidget);
        copyScreenshotToSystemClipboard(tester);

        // when
        await pressCtrlV(tester);

        // then
        expect(attachedFiles(tester).single.mimeType, 'image/png');

        await unmount(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      skip: Platform.isWindows,
    );

    testWidgets(
      'Bấm thông báo của Bình rồi bấm Cường ở danh sách → dán ảnh vào Cường '
      'vẫn nhận',
      (tester) async {
        // given — như trên nhưng bấm sang một hội thoại thứ ba
        final router = await pumpDesktopChatWithRouter(tester);
        router.push('/chat/$binh');
        await settle(tester);
        router.go('/chat/u_cuong');
        await settle(tester);
        expect(find.byType(ChatScreen), findsOneWidget);
        copyScreenshotToSystemClipboard(tester);

        // when
        await pressCtrlV(tester);

        // then
        expect(attachedFiles(tester).single.mimeType, 'image/png');

        await unmount(tester);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      skip: Platform.isWindows,
    );
  });
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

/// Gỡ khung chat khỏi cây widget rồi để các timer treo (VisibilityDetector, mốc
/// đã đọc) chạy nốt — timer còn chờ lúc test kết thúc bị coi là lỗi.
Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}
