import 'package:chat_frontend/data/attachment_repository.dart';
import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_file.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_image.dart';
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
  Attachment attachment({required String mime, required String name}) =>
      Attachment(
        id: 'att_1',
        url: 'https://example/anh.png?sig=old',
        mime: mime,
        size: 2048,
        name: name,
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
}
