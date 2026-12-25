import 'dart:convert';
import 'dart:io';

import 'package:chat_frontend/data/attachment_repository.dart';
import 'package:chat_frontend/data/bookmark_repository.dart';
import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/media_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/data/user_repository.dart';
import 'package:chat_frontend/features/share_receiver/incoming_share.dart';
import 'package:chat_frontend/features/share_receiver/share_receiver_screen.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:chat_frontend/services/auth_storage.dart';

import '../../helpers/fake_native_video_compressor.dart';
import '../../helpers/feature013_chat_repo_stubs.dart';

/// Widget test cho màn nhận chia sẻ từ hệ thống (share sheet → ViVi Chat).

class _FakeUserRepo implements UserRepository {
  @override
  Future<List<UserSummary>> search(String q) async => const [];

  @override
  Future<AppUser> fetchUserProfile(String userId) async =>
      throw UnimplementedError();
}

/// Ghi lại lời gọi upload; `failAll` mô phỏng upload hỏng.
class _FakeAttachmentRepo implements AttachmentRepository {
  _FakeAttachmentRepo({this.failAll = false});

  final bool failAll;
  final List<String> uploadedNames = [];
  final List<int> uploadedSizes = [];
  final List<int?> uploadedDurations = [];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();

  @override
  Future<Attachment> upload(
    List<int> bytes, {
    required String filename,
    int? durationMs,
    void Function(double progress)? onProgress,
  }) async {
    uploadedNames.add(filename);
    uploadedSizes.add(bytes.length);
    uploadedDurations.add(durationMs);
    if (failAll) throw Exception('upload failed');
    onProgress?.call(1.0);
    return Attachment(
      id: 'att_$filename',
      url: 'https://cdn.test/$filename',
      mime: 'image/jpeg',
      size: bytes.length,
      name: filename,
    );
  }
}

class _SentMessage {
  const _SentMessage(
    this.recipientId,
    this.text,
    this.attachment,
    this.clientId,
  );
  final String recipientId;
  final String text;
  final Attachment? attachment;
  final String? clientId;
}

class _FakeChatRepo
    with Feature013ChatRepoStubs
    implements
        MessageRepository,
        ConversationRepository,
        BookmarkRepository,
        MediaRepository,
        RoomRepository {
  final List<_SentMessage> sent = [];

  /// Người nhận (peerId hoặc roomId) mà mọi lần gửi đều hỏng, mô phỏng mạng
  /// chập chờn / server từ chối riêng hội thoại đó.
  final Set<String> failingRecipients = {};
  final List<String> attemptedClientIds = [];

  void _recordOrFail(
    String recipientId,
    String text,
    Attachment? attachment,
    String? clientId,
  ) {
    attemptedClientIds.add('$recipientId|$clientId');
    if (failingRecipients.contains(recipientId)) {
      throw Exception('gửi thất bại');
    }
    sent.add(_SentMessage(recipientId, text, attachment, clientId));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();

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
    ConversationSummary(
      conversationId: 'c_room_sales',
      type: 'room',
      name: 'Nhóm Kinh doanh',
      lastMessage: LastMessagePreview(
        id: 'm_y',
        text: 'chào nhóm',
        ts: DateTime.now().millisecondsSinceEpoch,
        senderIsMe: false,
      ),
    ),
  ];

  @override
  Future<ChatMessage> sendRoomMessage(
    String roomId,
    String text, {
    String? clientId,
    String? replyToMessageId,
    Attachment? attachment,
    String? stickerId,
    ContactRef? contact,
    LocationRef? location,
    List<String> mentionedUserIds = const [],
    bool mentionsAll = false,
    MessageTextFormat? format,
  }) async {
    _recordOrFail(roomId, text, attachment, clientId);
    return ChatMessage(
      id: 'm_${sent.length}',
      from: 'u_alice',
      to: roomId,
      text: text,
      ts: DateTime.now().millisecondsSinceEpoch,
      attachment: attachment,
    );
  }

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
  }) async {
    _recordOrFail(peerId, text, attachment, clientId);
    return ChatMessage(
      id: 'm_${sent.length}',
      from: 'u_alice',
      to: peerId,
      text: text,
      ts: DateTime.now().millisecondsSinceEpoch,
      attachment: attachment,
    );
  }
}

/// PNG 1x1 hợp lệ để `Image.file` trong khung xem trước giải mã được.
final _onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAE'
  'hQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('share_receiver_test');
  });

  tearDown(() async {
    if (tempDir.existsSync()) await tempDir.delete(recursive: true);
  });

  /// Tạo tệp thật trên đĩa vì màn hình đọc kích thước và bytes từ đường dẫn.
  ///
  /// Phải gọi trong [WidgetTester.runAsync]: bên ngoài, widget test dùng đồng hồ
  /// giả nên mọi future của `dart:io` treo vô hạn.
  /// Ảnh phải là PNG giải mã được vì khung xem trước dùng `Image.file`.
  Future<SharedFileRef> makeFile(
    WidgetTester tester,
    String name, {
    required int sizeBytes,
    SharedFileKind kind = SharedFileKind.image,
  }) async {
    final created = await tester.runAsync(() async {
      final file = File('${tempDir.path}/$name');
      final bytes = <int>[if (kind == SharedFileKind.image) ..._onePixelPng];
      bytes.addAll(
        List.filled((sizeBytes - bytes.length).clamp(0, sizeBytes), 0),
      );
      await file.writeAsBytes(bytes);
      return SharedFileRef(path: file.path, kind: kind);
    });
    return created!;
  }

  Widget wrap(
    IncomingShare share,
    _FakeChatRepo chatRepo,
    _FakeAttachmentRepo attachmentRepo,
  ) {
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
        attachmentRepositoryProvider.overrideWithValue(attachmentRepo),
        userRepositoryProvider.overrideWithValue(_FakeUserRepo()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: ShareReceiverScreen(share: share),
      ),
    );
  }

  /// Bấm gửi phải nằm trong [WidgetTester.runAsync]: luồng gửi đọc tệp thật từ
  /// đĩa, mà ngoài `runAsync` widget test chạy với đồng hồ giả nên future của
  /// `dart:io` không bao giờ hoàn thành và màn hình kẹt ở "Đang chuẩn bị...".
  ///
  /// Cũng không dùng `pumpAndSettle`: lớp phủ tiến trình có
  /// `CircularProgressIndicator` quay liên tục nên cây widget không bao giờ
  /// "đứng yên".
  Future<void> selectCarolAndShare(WidgetTester tester) async {
    await tester.tap(find.text('Carol Nguyen'));
    await tester.pump();

    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(ElevatedButton, 'Chia sẻ'));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await tester.pump();
    });
    await tester.pump();
  }

  group('Chia sẻ tệp', () {
    testWidgets('Ảnh + lời nhắn → gửi 1 tin kèm attachment và caption', (
      tester,
    ) async {
      final chatRepo = _FakeChatRepo();
      final attachmentRepo = _FakeAttachmentRepo();
      final photo = await makeFile(tester, 'photo.jpg', sizeBytes: 1024);

      await tester.pumpWidget(
        wrap(IncomingShare(files: [photo]), chatRepo, attachmentRepo),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.enterText(find.byType(TextField).last, 'xem cái này');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await selectCarolAndShare(tester);

      expect(attachmentRepo.uploadedNames, ['photo.jpg']);
      expect(chatRepo.sent, hasLength(1));
      expect(chatRepo.sent.single.recipientId, 'u_carol');
      expect(chatRepo.sent.single.text, 'xem cái này');
      expect(chatRepo.sent.single.attachment, isNotNull);

      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets(
      'Video quay màn hình (plugin trả kèm độ dài) → upload không kèm '
      'durationMs, để server không coi là tin thoại',
      (tester) async {
        final chatRepo = _FakeChatRepo();
        final attachmentRepo = _FakeAttachmentRepo();
        final recording = await makeFile(
          tester,
          'Screen_Recording_20261003.mp4',
          sizeBytes: 1024,
          kind: SharedFileKind.video,
        );
        final share = IncomingShare.fromSharedMedia([
          SharedMediaFile(
            path: recording.path,
            type: SharedMediaType.video,
            duration: 20000,
          ),
        ]);

        await tester.pumpWidget(wrap(share, chatRepo, attachmentRepo));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await selectCarolAndShare(tester);

        expect(attachmentRepo.uploadedNames, ['Screen_Recording_20261003.mp4']);
        expect(attachmentRepo.uploadedDurations, [null]);
        expect(chatRepo.sent, hasLength(1));

        await tester.pump(const Duration(seconds: 3));
      },
    );

    testWidgets(
      'Video lớn trên Android → nén trước rồi tải bản nén lên',
      (tester) async {
        final native = FakeNativeVideoCompressor(tempDir)
          ..compressedBytes = 2 * 1024 * 1024
          ..install();
        addTearDown(native.uninstall);
        final chatRepo = _FakeChatRepo();
        final attachmentRepo = _FakeAttachmentRepo();
        final recording = await makeFile(
          tester,
          'Screen_Recording.mov',
          sizeBytes: 9 * 1024 * 1024,
          kind: SharedFileKind.video,
        );

        await tester.pumpWidget(
          wrap(IncomingShare(files: [recording]), chatRepo, attachmentRepo),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await selectCarolAndShare(tester);

        expect(attachmentRepo.uploadedNames, ['Screen_Recording.mp4']);
        expect(attachmentRepo.uploadedSizes, [2 * 1024 * 1024]);
        expect(chatRepo.sent, hasLength(1));

        await tester.pump(const Duration(seconds: 3));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets('Tệp vượt hạn mức 20MB → không upload, không gửi', (
      tester,
    ) async {
      final chatRepo = _FakeChatRepo();
      final attachmentRepo = _FakeAttachmentRepo();
      final huge = await makeFile(
        tester,
        'huge.jpg',
        sizeBytes: SharedFileKind.image.maxBytes + 1,
      );

      await tester.pumpWidget(
        wrap(IncomingShare(files: [huge]), chatRepo, attachmentRepo),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await selectCarolAndShare(tester);

      expect(attachmentRepo.uploadedNames, isEmpty);
      expect(chatRepo.sent, isEmpty);
      expect(find.textContaining('Chưa gửi'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('Upload hỏng và không có lời nhắn → không báo thành công', (
      tester,
    ) async {
      final chatRepo = _FakeChatRepo();
      final attachmentRepo = _FakeAttachmentRepo(failAll: true);
      final photo = await makeFile(tester, 'photo.jpg', sizeBytes: 1024);

      await tester.pumpWidget(
        wrap(IncomingShare(files: [photo]), chatRepo, attachmentRepo),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await selectCarolAndShare(tester);

      expect(chatRepo.sent, isEmpty);
      expect(find.textContaining('Đã chia sẻ'), findsNothing);
      expect(find.textContaining('Chưa gửi'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
    });
  });

  /// Bấm "Chia sẻ" với những người nhận đã chọn sẵn (xem chú thích ở
  /// [selectCarolAndShare] về `runAsync`).
  Future<void> tapShare(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(ElevatedButton, 'Chia sẻ'));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await tester.pump();
    });
    await tester.pump();
  }

  Future<void> selectCarolAndSalesRoom(WidgetTester tester) async {
    await tester.tap(find.text('Carol Nguyen'));
    await tester.pump();
    await tester.tap(find.text('Nhóm'));
    await tester.pump();
    await tester.tap(find.text('Nhóm Kinh doanh'));
    await tester.pump();
  }

  testWidgets(
    'Mở từ màn nền xanh → biểu tượng thanh trạng thái đổi sang màu tối',
    (tester) async {
      tester.view.physicalSize = const Size(500, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(statusBarIconBrightness: Brightness.light),
      );
      await tester.pump();

      await tester.pumpWidget(
        wrap(
          const IncomingShare(files: [], text: 'https://example.com'),
          _FakeChatRepo(),
          _FakeAttachmentRepo(),
        ),
      );
      await tester.pumpAndSettle();

      final style = SystemChrome.latestStyle;
      expect(style?.statusBarIconBrightness, Brightness.dark);
      expect(style?.statusBarBrightness, Brightness.light);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  group('Chia sẻ tới nhiều người nhận', () {
    testWidgets(
      'Ảnh tải lên hỏng dù có lời nhắn → không gửi lời nhắn lẻ, không báo thành công',
      (tester) async {
        // given — trước đây lời nhắn vẫn được gửi riêng rồi báo "Đã chia sẻ"
        final chatRepo = _FakeChatRepo();
        final attachmentRepo = _FakeAttachmentRepo(failAll: true);
        final photo = await makeFile(tester, 'photo.jpg', sizeBytes: 1024);
        await tester.pumpWidget(
          wrap(IncomingShare(files: [photo]), chatRepo, attachmentRepo),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.enterText(find.byType(TextField).last, 'xem ảnh này');
        await tester.pump();

        // when
        await selectCarolAndSalesRoom(tester);
        await tapShare(tester);

        // then
        expect(chatRepo.sent, isEmpty, reason: 'thiếu tệp thì chưa gửi gì');
        expect(find.textContaining('Đã chia sẻ'), findsNothing);
        expect(find.textContaining('Chưa gửi'), findsOneWidget);

        await tester.pump(const Duration(seconds: 6));
      },
    );

    testWidgets(
      'Cá nhân + nhóm, gửi nhóm hỏng → giữ màn, báo rõ nhóm chưa nhận được',
      (tester) async {
        // given
        final chatRepo = _FakeChatRepo()..failingRecipients.add('c_room_sales');
        final attachmentRepo = _FakeAttachmentRepo();
        final photo = await makeFile(tester, 'photo.jpg', sizeBytes: 1024);
        await tester.pumpWidget(
          wrap(IncomingShare(files: [photo]), chatRepo, attachmentRepo),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // when
        await selectCarolAndSalesRoom(tester);
        await tapShare(tester);

        // then
        expect(chatRepo.sent.map((m) => m.recipientId), ['u_carol']);
        expect(find.textContaining('Đã chia sẻ'), findsNothing);
        expect(
          find.textContaining('Chưa gửi được tới Nhóm Kinh doanh'),
          findsOneWidget,
        );
        expect(find.byType(ShareReceiverScreen), findsOneWidget);

        await tester.pump(const Duration(seconds: 6));
      },
    );

    testWidgets(
      'Bấm Chia sẻ lại sau lỗi → chỉ gửi lại người còn lỗi, không tải lại tệp, cùng mã tin',
      (tester) async {
        // given — lần đầu nhóm hỏng
        final chatRepo = _FakeChatRepo()..failingRecipients.add('c_room_sales');
        final attachmentRepo = _FakeAttachmentRepo();
        final photo = await makeFile(tester, 'photo.jpg', sizeBytes: 1024);
        await tester.pumpWidget(
          wrap(IncomingShare(files: [photo]), chatRepo, attachmentRepo),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await selectCarolAndSalesRoom(tester);
        await tapShare(tester);
        final firstRoomAttempt = chatRepo.attemptedClientIds.firstWhere(
          (attempt) => attempt.startsWith('c_room_sales|'),
        );
        await tester.pump(const Duration(seconds: 6));

        // when — mạng ổn lại, bấm Chia sẻ lần nữa
        chatRepo.failingRecipients.clear();
        await tapShare(tester);

        // then
        expect(
          chatRepo.sent.map((m) => m.recipientId),
          ['u_carol', 'c_room_sales'],
          reason: 'Carol đã nhận ở lần đầu, không được gửi trùng',
        );
        expect(attachmentRepo.uploadedNames, ['photo.jpg']);
        expect(
          '${chatRepo.sent.last.recipientId}|${chatRepo.sent.last.clientId}',
          firstRoomAttempt,
          reason: 'gửi lại phải dùng đúng mã tin cũ để server chống trùng',
        );
        expect(
          find.textContaining('Đã chia sẻ tới 2 người nhận'),
          findsOneWidget,
        );

        await tester.pump(const Duration(seconds: 6));
      },
    );
  });

  group('Chia sẻ text/link', () {
    testWidgets('Link → đổ sẵn vào ô lời nhắn, không có preview tệp', (
      tester,
    ) async {
      final chatRepo = _FakeChatRepo();
      final attachmentRepo = _FakeAttachmentRepo();

      await tester.pumpWidget(
        wrap(
          const IncomingShare(text: 'https://vnexpress.net/bai-viet'),
          chatRepo,
          attachmentRepo,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('https://vnexpress.net/bai-viet'), findsOneWidget);
      expect(find.byType(Image), findsNothing);

      await selectCarolAndShare(tester);

      expect(attachmentRepo.uploadedNames, isEmpty);
      expect(chatRepo.sent, hasLength(1));
      expect(chatRepo.sent.single.text, 'https://vnexpress.net/bai-viet');
      expect(chatRepo.sent.single.attachment, isNull);

      await tester.pump(const Duration(seconds: 3));
    });
  });

  group('Phân loại nội dung nhận từ hệ thống', () {
    test('Text và URL không bị coi là tệp', () {
      final share = IncomingShare.fromSharedMedia([
        SharedMediaFile(path: 'ghi chú', type: SharedMediaType.text),
        SharedMediaFile(path: 'https://example.com', type: SharedMediaType.url),
      ]);

      expect(share.files, isEmpty);
      expect(share.text, 'ghi chú\nhttps://example.com');
      expect(share.isEmpty, isFalse);
    });

    test('Ảnh/video/tệp vào đúng loại kèm hạn mức riêng', () {
      final share = IncomingShare.fromSharedMedia([
        SharedMediaFile(path: '/tmp/a.jpg', type: SharedMediaType.image),
        SharedMediaFile(
          path: '/tmp/b.mp4',
          type: SharedMediaType.video,
          duration: 4200,
        ),
        SharedMediaFile(path: '/tmp/c.pdf', type: SharedMediaType.file),
      ]);

      expect(share.files.map((f) => f.kind), [
        SharedFileKind.image,
        SharedFileKind.video,
        SharedFileKind.file,
      ]);
      expect(share.files[2].kind.maxMegabytes, 200);
      expect(share.text, isNull);
    });

    test('Danh sách rỗng → isEmpty', () {
      expect(IncomingShare.fromSharedMedia(const []).isEmpty, isTrue);
    });
  });
}
