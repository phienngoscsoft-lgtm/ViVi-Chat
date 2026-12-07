import 'package:chat_frontend/features/chat/emoji/chomp_emoticon.dart';
import 'package:chat_frontend/features/chat/text/inline_markdown_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ChompEmoticon — biểu tượng `:v` trong bong bóng', () {
    testWidgets(
      'Bôi đen cả tin rồi Ctrl+C → clipboard nhận chữ `:v`, không phải ký tự lạ',
      (tester) async {
        // given — bong bóng "haha :v nhé" trong vùng chọn chữ như trên PC
        String? copiedText;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedText = (call.arguments as Map)['text'] as String?;
            }
            return null;
          },
        );
        final selectionFocus = FocusNode();
        addTearDown(selectionFocus.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SelectionArea(
                focusNode: selectionFocus,
                child: Text.rich(
                  TextSpan(
                    children: parseInlineMarkdown(
                      'haha :v nhé',
                      base: const TextStyle(fontSize: 14),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.byType(ChompEmoticon), findsOneWidget);
        selectionFocus.requestFocus();
        await tester.pump();

        // when
        await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
        await tester.pump();

        // then
        expect(copiedText, 'haha :v nhé');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  });

  group('chompEmoticonsAsPlainTextEmoji — cho thông báo hệ điều hành', () {
    test('`:v` đứng riêng → 😃 (thông báo chỉ hiện chữ thuần)', () {
      expect(chompEmoticonsAsPlainTextEmoji('An: haha :v'), 'An: haha 😃');
      expect(chompEmoticonsAsPlainTextEmoji(':V :v'), '😃 😃');
    });

    test('`abc:v`, `:vv` dính liền chữ → giữ nguyên', () {
      expect(chompEmoticonsAsPlainTextEmoji('abc:v :vv'), 'abc:v :vv');
    });
  });
}
