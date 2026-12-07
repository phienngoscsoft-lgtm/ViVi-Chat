import 'package:chat_frontend/features/chat/emoji/emoji_catalog.dart';
import 'package:chat_frontend/features/chat/widgets/emoji_grid_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  Future<void> pumpPanel(
    WidgetTester tester, {
    List<String> recentEmojis = const [],
    ValueChanged<String>? onPick,
    bool showCategoryBar = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: SizedBox(
            height: 300,
            child: EmojiGridPanel(
              recentEmojis: recentEmojis,
              onPick: onPick ?? (_) {},
              showCategoryBar: showCategoryBar,
            ),
          ),
        ),
      ),
    );
  }

  group('Danh mục emoji', () {
    test(
      'Có đủ 8 nhóm, mỗi nhóm có tiêu đề tiếng Việt, biểu tượng và emoji',
      () {
        expect(emojiSections.length, 8);
        for (final section in emojiSections) {
          expect(section.title, isNotEmpty);
          expect(section.emojis, isNotEmpty);
        }
        // Thanh nhóm ở đáy phân biệt các nhóm bằng biểu tượng nên không nhóm nào
        // được trùng biểu tượng với nhóm khác.
        final icons = emojiSections.map((s) => s.icon).toSet();
        expect(icons.length, emojiSections.length);
      },
    );

    test('Nhóm đầu tiên là "Cảm xúc" — mở bảng thấy ngay', () {
      expect(emojiSections.first.title, 'Cảm xúc');
      expect(emojiSections.first.emojis, contains('😀'));
    });
  });

  group('EmojiGridPanel', () {
    testWidgets('Chưa dùng emoji nào → không hiện mục "Gần đây"', (
      tester,
    ) async {
      await pumpPanel(tester);

      expect(find.text('Gần đây'), findsNothing);
      expect(find.text('Cảm xúc'), findsOneWidget);
    });

    testWidgets('Có emoji gần đây → mục "Gần đây" nằm trên các nhóm', (
      tester,
    ) async {
      await pumpPanel(tester, recentEmojis: const ['🎉', '❤️']);

      final recentY = tester.getTopLeft(find.text('Gần đây')).dy;
      final firstSectionY = tester.getTopLeft(find.text('Cảm xúc')).dy;
      expect(recentY, lessThan(firstSectionY));
    });

    testWidgets('Chạm emoji ở mục "Gần đây" → gọi onPick với đúng ký tự', (
      tester,
    ) async {
      final picked = <String>[];
      await pumpPanel(tester, recentEmojis: const ['🎉'], onPick: picked.add);

      await tester.tap(find.text('🎉'));
      await tester.pump();

      expect(picked, ['🎉']);
    });

    testWidgets('Chạm emoji trong nhóm → gọi onPick với đúng ký tự', (
      tester,
    ) async {
      final picked = <String>[];
      await pumpPanel(tester, onPick: picked.add);

      await tester.tap(find.text('😀').first);
      await tester.pump();

      expect(picked, ['😀']);
    });

    testWidgets('Mặc định không hiện thanh nhóm ở đáy', (tester) async {
      await pumpPanel(tester);

      expect(find.byIcon(Icons.flag_outlined), findsNothing);
    });

    testWidgets('Bật thanh nhóm → có đủ biểu tượng của mọi nhóm', (
      tester,
    ) async {
      await pumpPanel(tester, showCategoryBar: true);

      for (final section in emojiSections) {
        expect(
          find.byIcon(section.icon),
          findsOneWidget,
          reason: 'thiếu biểu tượng nhóm "${section.title}"',
        );
      }
    });

    testWidgets('Có emoji gần đây → thanh nhóm có thêm ô "Gần đây"', (
      tester,
    ) async {
      await pumpPanel(
        tester,
        recentEmojis: const ['🎉'],
        showCategoryBar: true,
      );

      expect(find.byIcon(Icons.access_time), findsOneWidget);
    });

    testWidgets('Chạm biểu tượng nhóm → lưới cuộn tới nhóm đó', (tester) async {
      await pumpPanel(tester, showCategoryBar: true);

      // given — nhóm "Cờ" nằm cuối, chưa nhìn thấy khi mới mở
      final flagsSection = emojiSections.last;
      expect(find.text(flagsSection.title), findsNothing);

      // when
      await tester.tap(find.byIcon(flagsSection.icon));
      await tester.pumpAndSettle();

      // then
      expect(find.text(flagsSection.title), findsOneWidget);
    });
  });
}
