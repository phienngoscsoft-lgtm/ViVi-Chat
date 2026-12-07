import 'package:chat_frontend/core/widgets/in_app_notification_banner.dart';
import 'package:chat_frontend/features/chat/emoji/chomp_emoticon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('InAppNotificationBanner — nội dung tin', () {
    Future<void> showBanner(WidgetTester tester, String body) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => InAppNotificationBanner.show(
                context: context,
                title: 'An',
                body: body,
                onTap: () {},
                seed: 'chat_1',
              ),
              child: const Text('show'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('show'));
      await tester.pump();
      addTearDown(InAppNotificationBanner.dismissCurrent);
    }

    testWidgets('Tin có `:v` → banner vẽ biểu tượng, không hiện chữ `:v`', (
      tester,
    ) async {
      await showBanner(tester, 'haha :v');

      expect(find.byType(ChompEmoticon), findsOneWidget);
      expect(find.textContaining('haha', findRichText: true), findsOneWidget);
    });

    testWidgets('Tin chữ thường → không có biểu tượng `:v`', (tester) async {
      await showBanner(tester, 'abc:v xin chào');

      expect(find.byType(ChompEmoticon), findsNothing);
      expect(
        find.textContaining('abc:v xin chào', findRichText: true),
        findsOneWidget,
      );
    });
  });
}
