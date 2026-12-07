import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/attachment_repository.dart';
import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_image.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

const _expiredUrl =
    'http://localhost:9000/chat-attachments/img/old.png?sig=old';
const _refreshedUrl =
    'http://localhost:9000/chat-attachments/img/fresh.png?sig=new';
const _reloadedMessageUrl =
    'http://localhost:9000/chat-attachments/img/fresh.png?sig=history';

/// Ảnh PNG 1×1 hợp lệ — đủ để engine giải mã ra điểm ảnh thật.
final _onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

/// Kho ảnh giả thay cho cache đĩa + storage thật. Ảnh CHƯA có trong cache, nên
/// mỗi lượt tải đều phải đi lấy bằng link: link đã hết hạn bị từ chối 403 như
/// MinIO làm với presigned URL quá hạn, link còn hạn trả về ảnh.
class _FakeImageStorage extends Fake implements BaseCacheManager {
  final List<String> requestedUrls = [];
  final MemoryCacheSystem _files = MemoryCacheSystem();

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) async* {
    requestedUrls.add(url);
    if (url == _expiredUrl) {
      throw const HttpExceptionWithStatus(403, 'Invalid statusCode: 403');
    }
    final file = await _files.createFile('image_${requestedUrls.length}.png');
    await file.writeAsBytes(_onePixelPng);
    yield FileInfo(
      file,
      FileSource.Online,
      DateTime.now().add(const Duration(days: 7)),
      url,
    );
  }
}

/// Fake repository ghi lại các lượt refresh — không gọi mạng thật.
class _FakeAttachmentRepository implements AttachmentRepository {
  _FakeAttachmentRepository({this.shouldFail = false, this.responseGate});

  final bool shouldFail;

  /// Non-null → lượt refresh treo cho tới khi test mở cổng, để dựng đúng thứ
  /// tự "ảnh báo lỗi trước / link mới về trước".
  final Completer<void>? responseGate;
  final List<String> refreshCalls = [];

  /// Bubble ảnh không xem nội dung văn bản — chỉ TextViewer dùng.
  @override
  Future<String> fetchTextContent(String url) async => '';

  @override
  Future<Attachment> refreshUrl(String attachmentId) async {
    refreshCalls.add(attachmentId);
    await responseGate?.future;
    if (shouldFail) {
      throw Exception('refresh failed');
    }
    return Attachment(
      id: attachmentId,
      url: _refreshedUrl,
      urlExpiresAt: DateTime.now()
          .add(const Duration(minutes: 15))
          .millisecondsSinceEpoch,
      mime: 'application/octet-stream',
      size: 0,
    );
  }

  @override
  Future<Attachment> upload(
    List<int> bytes, {
    required String filename,
    int? durationMs,
    void Function(double progress)? onProgress,
  }) => throw UnimplementedError();
}

Attachment _attachment({required bool expired}) => Attachment(
  id: 'att_test1',
  url: _expiredUrl,
  urlExpiresAt: DateTime.now()
      .add(Duration(minutes: expired ? -5 : 15))
      .millisecondsSinceEpoch,
  mime: 'image/png',
  size: 123,
  width: 100,
  height: 100,
);

Widget _wrap(_FakeAttachmentRepository repo, Attachment attachment) {
  return ProviderScope(
    overrides: [attachmentRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: MessageBubbleImage(attachment: attachment, heroTag: 'h1'),
      ),
    ),
  );
}

/// Chờ tải + giải mã ảnh xong. Giải mã chạy ngoài vùng thời gian giả của
/// widget test nên phải nhường cho vòng lặp sự kiện thật giữa các khung hình.
Future<void> _settleImageLoading(WidgetTester tester) async {
  const rounds = 5;
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 600));
  }
}

bool _showsImagePixels(WidgetTester tester) => tester
    .widgetList<RawImage>(find.byType(RawImage))
    .any((raw) => raw.image != null);

final _loadingSpinner = find.byType(CircularProgressIndicator);
final _brokenImageIcon = find.byIcon(Icons.broken_image);

void main() {
  late _FakeImageStorage storage;

  setUp(() {
    storage = _FakeImageStorage();
    // Gán thẳng, không đọc giá trị cũ để trả lại: đọc là khởi tạo cache manager
    // thật, thứ cần plugin hệ điều hành mà widget test không có.
    CachedNetworkImageProvider.defaultCacheManager = storage;
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  });

  group('MessageBubbleImage — Feature 016 auto refresh link', () {
    testWidgets('URL đã hết hạn → tự xin link mới rồi render bằng URL tươi', (
      tester,
    ) async {
      final repo = _FakeAttachmentRepository();

      await tester.pumpWidget(_wrap(repo, _attachment(expired: true)));
      // initState phát hiện hết hạn → gọi refresh ngay, không chờ lỗi ảnh.
      expect(repo.refreshCalls, ['att_test1']);

      // Sau khi refresh xong, CachedNetworkImage rebuild với URL mới.
      await tester.pump();
      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(image.imageUrl, contains('sig=new'));
      // Cache key ổn định theo id — không phụ thuộc query string chữ ký.
      expect(image.cacheKey, 'att_test1');
    });

    testWidgets('URL còn hạn → không refresh trước khi render', (tester) async {
      final repo = _FakeAttachmentRepository();

      await tester.pumpWidget(_wrap(repo, _attachment(expired: false)));

      expect(repo.refreshCalls, isEmpty);
      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(image.imageUrl, contains('sig=old'));
    });

    testWidgets('Refresh thất bại → không crash, chỉ thử đúng một lần', (
      tester,
    ) async {
      final repo = _FakeAttachmentRepository(shouldFail: true);

      await tester.pumpWidget(_wrap(repo, _attachment(expired: true)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Guard _refreshTried — lỗi không kích hoạt vòng lặp refresh.
      expect(repo.refreshCalls, ['att_test1']);
      // Widget vẫn render (placeholder/errorWidget), không exception.
      expect(find.byType(MessageBubbleImage), findsOneWidget);
    });
  });

  // Mở lại hội thoại sau khi app ngủ lâu: tin nhắn lấy từ cache cục bộ mang
  // link đã quá hạn (link chỉ sống 15 phút), và ảnh mới nhận chưa từng được
  // tải về máy. Ảnh cache theo `attachment.id`, nên thư viện coi link cũ và
  // link mới là cùng một ảnh — có link mới cũng không tự tải lại.
  group('MessageBubbleImage — ảnh chưa có trong cache, link đã hết hạn', () {
    testWidgets(
      'Link cũ báo lỗi trước, link mới về sau → tự tải lại và hiện ảnh',
      (tester) async {
        final refreshGate = Completer<void>();
        final repo = _FakeAttachmentRepository(responseGate: refreshGate);

        await tester.pumpWidget(_wrap(repo, _attachment(expired: true)));
        await _settleImageLoading(tester);
        expect(storage.requestedUrls, [_expiredUrl]);

        refreshGate.complete();
        await _settleImageLoading(tester);

        expect(storage.requestedUrls, [_expiredUrl, _refreshedUrl]);
        expect(_showsImagePixels(tester), isTrue);
        expect(_brokenImageIcon, findsNothing);
      },
    );

    testWidgets(
      'Link mới về trước khi link cũ kịp báo lỗi → vẫn tải lại bằng link mới',
      (tester) async {
        final repo = _FakeAttachmentRepository();

        await tester.pumpWidget(_wrap(repo, _attachment(expired: true)));
        await _settleImageLoading(tester);

        expect(storage.requestedUrls, [_expiredUrl, _refreshedUrl]);
        expect(_showsImagePixels(tester), isTrue);
      },
    );

    testWidgets(
      'Đang chờ link mới → vẫn hiện vòng xoay, không nháy biểu tượng ảnh hỏng',
      (tester) async {
        final refreshGate = Completer<void>();
        final repo = _FakeAttachmentRepository(responseGate: refreshGate);

        await tester.pumpWidget(_wrap(repo, _attachment(expired: true)));
        await _settleImageLoading(tester);

        expect(_loadingSpinner, findsOneWidget);
        expect(_brokenImageIcon, findsNothing);

        // Mở cổng để không còn Future treo khi test kết thúc.
        refreshGate.complete();
        await _settleImageLoading(tester);
      },
    );

    testWidgets('Không xin được link mới → hiện biểu tượng ảnh hỏng', (
      tester,
    ) async {
      final repo = _FakeAttachmentRepository(shouldFail: true);

      await tester.pumpWidget(_wrap(repo, _attachment(expired: true)));
      await _settleImageLoading(tester);

      expect(_brokenImageIcon, findsOneWidget);
      expect(_loadingSpinner, findsNothing);
      expect(
        storage.requestedUrls,
        [_expiredUrl],
        reason: 'không có link nào mới hơn thì không tải lại vô ích',
      );
    });

    testWidgets(
      'Ô ảnh đang lỗi, lịch sử từ server về mang link mới → tự tải lại',
      (tester) async {
        final repo = _FakeAttachmentRepository(shouldFail: true);
        final cachedMessageAttachment = _attachment(expired: true);

        await tester.pumpWidget(_wrap(repo, cachedMessageAttachment));
        await _settleImageLoading(tester);
        expect(_brokenImageIcon, findsOneWidget);

        final reloadedMessageAttachment = cachedMessageAttachment.copyWithUrl(
          url: _reloadedMessageUrl,
          urlExpiresAt: DateTime.now()
              .add(const Duration(minutes: 15))
              .millisecondsSinceEpoch,
        );
        await tester.pumpWidget(_wrap(repo, reloadedMessageAttachment));
        await _settleImageLoading(tester);

        expect(storage.requestedUrls, [_expiredUrl, _reloadedMessageUrl]);
        expect(_showsImagePixels(tester), isTrue);
        expect(_brokenImageIcon, findsNothing);
      },
    );
  });

  group('MessageBubbleImage — ảnh đã hiện thì không tải lại vô cớ', () {
    testWidgets(
      'Tin nhắn được nạp lại với link ký mới → giữ nguyên ảnh đang hiện',
      (tester) async {
        final repo = _FakeAttachmentRepository();
        final shownAttachment = _attachment(
          expired: false,
        ).copyWithUrl(url: _refreshedUrl);

        await tester.pumpWidget(_wrap(repo, shownAttachment));
        await _settleImageLoading(tester);
        expect(_showsImagePixels(tester), isTrue);

        await tester.pumpWidget(
          _wrap(repo, shownAttachment.copyWithUrl(url: _reloadedMessageUrl)),
        );
        await tester.pump();

        expect(
          _showsImagePixels(tester),
          isTrue,
          reason: 'đổi chữ ký link không được làm ảnh nháy về trạng thái tải',
        );
        expect(storage.requestedUrls, [_refreshedUrl]);
      },
    );
  });
}
