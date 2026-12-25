import 'package:cached_network_image/cached_network_image.dart';
import 'package:chat_frontend/data/attachment_repository.dart';
import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_file.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_image.dart';
import 'package:chat_frontend/features/chat/widgets/single_media_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Caption — ảnh/tệp gửi kèm lời nhắn trong CÙNG một tin (giống Zalo). Backend
/// cho `text` đi kèm `attachment`; bubble phải hiện cả hai, và ảnh có caption
/// thì nằm trong khung bubble thay vì thả trần.
class _StubAttachmentRepository implements AttachmentRepository {
  @override
  Future<String> fetchTextContent(String url) async => '';

  @override
  Future<Attachment> refreshUrl(String attachmentId) async =>
      throw UnimplementedError();

  @override
  Future<Attachment> upload(
    List<int> bytes, {
    required String filename,
    int? durationMs,
    void Function(double progress)? onProgress,
  }) => throw UnimplementedError();
}

void main() {
  Attachment attachment({
    required String mime,
    required String name,
    int? width,
    int? height,
  }) => Attachment(
    id: 'att_1',
    url: 'https://example/anh.png?sig=old',
    mime: mime,
    size: 2048,
    name: name,
    width: width,
    height: height,
  );

  Widget wrap(Widget child) => ProviderScope(
    overrides: [
      attachmentRepositoryProvider.overrideWithValue(
        _StubAttachmentRepository(),
      ),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(body: Center(child: child)),
    ),
  );

  Widget bubble({
    required String text,
    required String contentType,
    required Attachment file,
  }) => MessageBubble(
    text: text,
    timestamp: DateTime(2026, 8, 4, 10, 30),
    isMe: true,
    isClusterHead: true,
    isClusterTail: true,
    isLastFromMe: true,
    contentType: contentType,
    attachment: file,
  );

  testWidgets('Ảnh kèm lời nhắn → hiện ảnh VÀ caption dưới ảnh', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        bubble(
          text: 'Ảnh chuyến đi tuần trước nhé',
          contentType: 'image',
          file: attachment(mime: 'image/png', name: 'anh.png'),
        ),
      ),
    );

    expect(find.byType(MessageBubbleImage), findsOneWidget);
    expect(find.textContaining('Ảnh chuyến đi tuần trước nhé'), findsOneWidget);
  });

  testWidgets('Tệp kèm lời nhắn → hiện thẻ tệp VÀ caption', (tester) async {
    await tester.pumpWidget(
      wrap(
        bubble(
          text: 'Báo giá bản mới nhất',
          contentType: 'file',
          file: attachment(mime: 'application/pdf', name: 'bao-gia.pdf'),
        ),
      ),
    );

    expect(find.byType(MessageBubbleFile), findsOneWidget);
    expect(find.textContaining('Báo giá bản mới nhất'), findsOneWidget);
  });

  testWidgets('Ảnh không kèm lời nhắn → chỉ có ảnh, không có dòng chữ nào', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        bubble(
          text: '',
          contentType: 'image',
          file: attachment(mime: 'image/png', name: 'anh.png'),
        ),
      ),
    );

    expect(find.byType(MessageBubbleImage), findsOneWidget);
    expect(find.byKey(const ValueKey('attachment_caption')), findsNothing);
  });

  group('Ảnh kèm lời nhắn kiểu Zalo', () {
    /// Khung bong bóng: hộp có trang trí gần nhất bọc ngoài ảnh.
    Rect frameRect(WidgetTester tester) => tester.getRect(
      find
          .ancestor(
            of: find.byType(MessageBubbleImage),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Container &&
                  widget.decoration is BoxDecoration &&
                  widget.constraints != null,
            ),
          )
          .first,
    );

    Future<void> pumpCaptioned(
      WidgetTester tester, {
      required String text,
      required int width,
      required int height,
      double screenWidth = 1200,
    }) async {
      tester.view.physicalSize = Size(screenWidth, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        wrap(
          bubble(
            text: text,
            contentType: 'image',
            file: attachment(
              mime: 'image/png',
              name: 'anh.png',
              width: width,
              height: height,
            ),
          ),
        ),
      );
    }

    testWidgets('Chữ ngắn → ảnh vẫn to, dán sát mép trên và hai bên khung', (
      tester,
    ) async {
      await pumpCaptioned(tester, text: 'hahaha', width: 1824, height: 1000);

      final frame = frameRect(tester);
      final image = tester.getRect(find.byType(MessageBubbleImage));
      expect(image.width, closeTo(kSingleMediaMaxWidth, 3));
      // Chỉ còn viền mảnh 1px giữa ảnh và mép khung.
      expect(image.left - frame.left, lessThanOrEqualTo(1));
      expect(frame.right - image.right, lessThanOrEqualTo(1));
      expect(image.top - frame.top, lessThanOrEqualTo(1));
    });

    testWidgets('Chữ nằm dưới ảnh và có lề, không dính mép khung', (
      tester,
    ) async {
      await pumpCaptioned(tester, text: 'hahaha', width: 1824, height: 1000);

      final image = tester.getRect(find.byType(MessageBubbleImage));
      final caption = tester.getRect(
        find.byKey(const ValueKey('attachment_caption')),
      );
      expect(caption.top, greaterThan(image.bottom));
      expect(caption.left - image.left, greaterThanOrEqualTo(10));
    });

    testWidgets('Chữ dài → xuống dòng theo bề ngang ảnh, khung không phình', (
      tester,
    ) async {
      await pumpCaptioned(
        tester,
        text: 'Nội dung nghiệm thu sáng nay ' * 12,
        width: 400,
        height: 400,
      );

      final frame = frameRect(tester);
      final image = tester.getRect(find.byType(MessageBubbleImage));
      expect(frame.width - image.width, lessThanOrEqualTo(2));
    });

    group('Ảnh dọc hẹp', () {
      const longText =
          'Cái này em thấy chỉ là lịch sử tìm kiếm tên với nhóm chat, có cũng '
          'được mà không có cũng không ảnh hưởng nhiều lắm, vì nhóm nội bộ ít '
          'biến động.';

      testWidgets('Chữ dài → khung trải rộng theo chữ, ảnh nằm chính giữa', (
        tester,
      ) async {
        await pumpCaptioned(tester, text: longText, width: 460, height: 957);

        final frame = frameRect(tester);
        final image = tester.getRect(find.byType(MessageBubbleImage));
        expect(frame.width, closeTo(kSingleMediaMaxWidth, 3));
        expect(image.center.dx, closeTo(frame.center.dx, 1));
        expect(image.width / image.height, closeTo(460 / 957, 0.02));
        // Vẫn dán sát mép trên khung.
        expect(image.top - frame.top, lessThanOrEqualTo(1));
      });

      testWidgets('Chữ ngắn → khung ôm sát ảnh, không có nền thừa', (
        tester,
      ) async {
        await pumpCaptioned(tester, text: 'ok', width: 460, height: 957);

        final frame = frameRect(tester);
        final image = tester.getRect(find.byType(MessageBubbleImage));
        expect(frame.width - image.width, lessThanOrEqualTo(2));
      });

      testWidgets(
        'Màn điện thoại, chữ dài → khung không tràn màn, ảnh ở giữa',
        (tester) async {
          await pumpCaptioned(
            tester,
            text: longText,
            width: 460,
            height: 957,
            screenWidth: 360,
          );

          final frame = frameRect(tester);
          final image = tester.getRect(find.byType(MessageBubbleImage));
          expect(tester.takeException(), isNull);
          expect(frame.width, lessThan(360));
          expect(image.center.dx, closeTo(frame.center.dx, 1));
        },
      );
    });

    testWidgets('Màn hẹp như điện thoại → ảnh co lại, giữ tỉ lệ gốc', (
      tester,
    ) async {
      await pumpCaptioned(
        tester,
        text: 'hahaha',
        width: 1600,
        height: 1000,
        screenWidth: 360,
      );

      final image = tester.getSize(find.byType(MessageBubbleImage));
      expect(tester.takeException(), isNull);
      expect(image.width, lessThan(360));
      expect(image.aspectRatio, closeTo(1.6, 0.02));
    });
  });

  testWidgets('Tin đã thu hồi → caption biến mất cùng ảnh', (tester) async {
    await tester.pumpWidget(
      wrap(
        MessageBubble(
          text: 'lời nhắn không được lộ',
          timestamp: DateTime(2026, 8, 4, 10, 30),
          isMe: true,
          isClusterHead: true,
          isClusterTail: true,
          isLastFromMe: true,
          contentType: 'image',
          attachment: attachment(mime: 'image/png', name: 'anh.png'),
          isRecalled: true,
        ),
      ),
    );

    expect(find.byType(MessageBubbleImage), findsNothing);
    expect(find.text('lời nhắn không được lộ'), findsNothing);
    expect(find.text('Tin nhắn đã thu hồi'), findsOneWidget);
  });

  testWidgets(
    'Ảnh lớn trên điện thoại → giải mã sát cỡ vẽ, không theo khung tối đa',
    (tester) async {
      // given — iPhone 390pt, màn 3x
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      // when
      await tester.pumpWidget(
        wrap(
          bubble(
            text: '',
            contentType: 'image',
            file: attachment(
              mime: 'image/jpeg',
              name: 'anh.jpg',
              width: 1600,
              height: 1200,
            ),
          ),
        ),
      );

      // then — đủ nét cho chỗ vẽ, dư không quá một bậc làm tròn
      final image = find.byType(CachedNetworkImage);
      final drawnPixels = tester.getSize(image).width * 3;
      final decodedPixels = tester
          .widget<CachedNetworkImage>(image)
          .memCacheWidth!;
      expect(decodedPixels, greaterThanOrEqualTo(drawnPixels.floor()));
      expect(decodedPixels, lessThan(drawnPixels + 110 * 3));
      expect(decodedPixels, lessThan(kSingleMediaMaxWidth * 3));
    },
  );
}
