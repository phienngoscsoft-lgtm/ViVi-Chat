import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/data/models/sticker.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Nút ❤️ thả nhanh trên tin đính kèm (mobile).
void main() {
  const imageAttachment = Attachment(
    url: 'https://cdn.test/photo.png',
    mime: 'image/png',
    size: 1024,
    width: 800,
    height: 600,
  );

  const sticker = Sticker(
    id: 'st_1',
    url: 'https://cdn.test/sticker.png',
    mime: 'image/png',
    width: 256,
    height: 256,
  );

  Widget wrapMessage({
    required String contentType,
    Attachment? attachment,
    Sticker? sticker,
    ValueChanged<String>? onReactionSelect,
  }) => ProviderScope(
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: MessageBubble(
          text: '',
          timestamp: DateTime(2026, 9, 30, 9, 41),
          isMe: true,
          // Tin cuối cụm → có dòng giờ dưới ảnh, chính là thứ từng kéo
          // nút tim tụt xuống.
          isClusterHead: true,
          isClusterTail: true,
          isLastFromMe: false,
          contentType: contentType,
          attachment: attachment,
          sticker: sticker,
          onReactionSelect: onReactionSelect ?? (_) {},
        ),
      ),
    ),
  );

  void useMobileViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets(
    'Tin ảnh có dòng giờ → nút tim vắt qua mép dưới ảnh, không tụt xuống dòng giờ',
    (tester) async {
      // given
      useMobileViewport(tester);
      await tester.pumpWidget(
        wrapMessage(contentType: 'image', attachment: imageAttachment),
      );

      // when
      final heartRect = tester.getRect(
        find.byIcon(Icons.favorite_border_rounded),
      );
      final imageRect = tester.getRect(find.byType(MessageBubbleImage));
      final timeRect = tester.getRect(find.text('09:41'));

      // then
      expect(
        heartRect.top,
        lessThan(imageRect.bottom),
        reason: 'nút tim phải chạm vào ảnh',
      );
      expect(
        heartRect.bottom,
        lessThanOrEqualTo(timeRect.top),
        reason: 'nút tim không được lấn xuống ngang dòng giờ',
      );
    },
  );

  testWidgets('Chạm nút tim trên tin ảnh → thả ❤️', (tester) async {
    useMobileViewport(tester);
    String? selectedEmoji;
    await tester.pumpWidget(
      wrapMessage(
        contentType: 'image',
        attachment: imageAttachment,
        onReactionSelect: (emoji) => selectedEmoji = emoji,
      ),
    );

    await tester.tap(find.byIcon(Icons.favorite_border_rounded));

    expect(selectedEmoji, '❤️');
  });

  testWidgets('Tin sticker → KHÔNG có nút tim thả nhanh', (tester) async {
    useMobileViewport(tester);

    await tester.pumpWidget(
      wrapMessage(contentType: 'sticker', sticker: sticker),
    );

    expect(find.byIcon(Icons.favorite_border_rounded), findsNothing);
  });
}
