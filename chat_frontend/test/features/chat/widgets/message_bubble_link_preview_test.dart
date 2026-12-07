import 'package:chat_frontend/data/models/link_preview.dart';
import 'package:chat_frontend/features/chat/widgets/link_preview_card.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tin chữ có kèm link: thẻ xem trước chỉ là phần bổ sung, không được thay
/// cho nội dung. Trước đây hễ tin có `linkPreview` là bubble vẽ mỗi thẻ →
/// toàn bộ phần chữ người gửi viết quanh link biến mất.
void main() {
  const url = 'https://developer.apple.com/account/resources/certificates/add';
  const preview = LinkPreview(url: url, title: 'Sign In - Apple');

  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  MessageBubble buildBubble({required String text}) => MessageBubble(
    text: text,
    timestamp: DateTime(2026, 10, 6, 9, 15),
    isMe: true,
    isClusterHead: true,
    isClusterTail: true,
    isLastFromMe: true,
    linkPreview: preview,
  );

  LinkPreviewCard cardOf(WidgetTester tester) =>
      tester.widget<LinkPreviewCard>(find.byType(LinkPreviewCard));

  testWidgets('Tin nhiều dòng có link ở giữa → hiện đủ nội dung VÀ thẻ link', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrap(
        buildBubble(
          text:
              'Vào $url và đăng nhập.\n\n'
              '1. Kéo xuống mục Software, chọn Developer ID.\n'
              '2. Bấm Download, gửi lại em file vừa tải về.',
        ),
      ),
    );

    expect(
      find.textContaining('Kéo xuống mục Software', findRichText: true),
      findsOneWidget,
      reason: 'phần chữ quanh link không được bị thẻ xem trước thay thế',
    );
    expect(
      find.textContaining('Bấm Download', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Sign In - Apple'), findsOneWidget);
    expect(
      cardOf(tester).showUrl,
      isFalse,
      reason: 'URL đã nằm trong phần chữ, thẻ không in lại lần nữa',
    );
  });

  testWidgets(
    'Tin chỉ có đúng một link → thẻ thay cho dòng chữ, URL in 1 lần',
    (tester) async {
      await tester.pumpWidget(wrap(buildBubble(text: '  $url\n')));

      expect(cardOf(tester).showUrl, isTrue);
      expect(find.textContaining(url, findRichText: true), findsOneWidget);
      expect(find.text('Sign In - Apple'), findsOneWidget);
    },
  );
}
