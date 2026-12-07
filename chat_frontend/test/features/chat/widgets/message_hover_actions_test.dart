import 'package:chat_frontend/features/chat/widgets/message_hover_actions.dart';
import 'package:chat_frontend/features/chat/widgets/share_arrow_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Thanh hành động hiện khi rê chuột lên bong bóng tin nhắn.
void main() {
  Widget host({VoidCallback? onForward}) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(
      body: HoverActionRow(onReply: () {}, onForward: onForward, onMore: () {}),
    ),
  );

  testWidgets('Tin chuyển tiếp được → có nút chia sẻ', (tester) async {
    await tester.pumpWidget(host(onForward: () {}));

    expect(find.byType(ShareArrowIcon), findsOneWidget);
  });

  // Nhắc hẹn không chuyển tiếp được (backend trả FORWARD_NOT_SUPPORTED) →
  // ChatScreen truyền onForward null; nút phải biến mất chứ không phải bấm vào
  // rồi im lặng.
  testWidgets('Tin không chuyển tiếp được → ẩn hẳn nút chia sẻ', (
    tester,
  ) async {
    await tester.pumpWidget(host());

    expect(find.byType(ShareArrowIcon), findsNothing);
    expect(find.byIcon(Icons.format_quote), findsOneWidget);
    expect(find.byIcon(Icons.more_horiz), findsOneWidget);
  });
}
