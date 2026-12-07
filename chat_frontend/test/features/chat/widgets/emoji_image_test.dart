import 'package:chat_frontend/features/chat/widgets/emoji_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  Future<void> pumpEmoji(WidgetTester tester, String emoji) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Center(child: EmojiImage(emoji: emoji, size: 22)),
        ),
      ),
    );
  }

  group('Kích thước khung', () {
    testWidgets('Emoji có ảnh Fluent → khung đúng size × size', (tester) async {
      await pumpEmoji(tester, '👍');
      expect(tester.getSize(find.byType(EmojiImage)), const Size(22, 22));
    });

    testWidgets('Emoji không có ảnh (fallback Text) → vẫn đúng size × size, '
        'không cao hơn theo line height', (tester) async {
      // Nếu fallback để Text tự đo, hộp chữ cao ~30px và glyph vẽ theo
      // baseline → 👍 tụt xuống so với icon Material đứng cùng hàng.
      await pumpEmoji(tester, '🙂');
      expect(tester.getSize(find.byType(EmojiImage)), const Size(22, 22));
    });

    testWidgets('Ảnh và fallback có cùng tâm dọc khi đứng cùng Row', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.emoji_emotions_outlined, size: 22),
                  EmojiImage(emoji: '🙂', size: 22),
                ],
              ),
            ),
          ),
        ),
      );
      expect(
        tester.getCenter(find.byType(EmojiImage)).dy,
        tester.getCenter(find.byType(Icon)).dy,
      );
    });
  });
}
