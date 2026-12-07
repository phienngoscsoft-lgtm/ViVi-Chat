import 'package:chat_frontend/core/theme/app_colors.dart';
import 'package:chat_frontend/features/chat/widgets/composer_picker_tab_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  const items = [
    ComposerPickerTabItem.label(id: 'gif', label: 'GIF'),
    ComposerPickerTabItem.icon(
      id: 'emoji',
      icon: Icons.emoji_emotions_outlined,
      label: 'Emoji',
    ),
    ComposerPickerTabItem.icon(
      id: 'sticker:recent',
      icon: Icons.access_time,
      label: 'Sticker gần đây',
    ),
  ];

  Future<void> pumpStrip(
    WidgetTester tester, {
    String activeId = 'emoji',
    ValueChanged<String>? onSelect,
    VoidCallback? onOpenStore,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: ComposerPickerTabStrip(
            items: items,
            activeId: activeId,
            onSelect: onSelect ?? (_) {},
            onOpenStore: onOpenStore ?? () {},
          ),
        ),
      ),
    );
  }

  group('ComposerPickerTabStrip', () {
    testWidgets('Hiện đủ các ô nguồn + nút kho sticker ghim bên phải', (
      tester,
    ) async {
      await pumpStrip(tester);

      expect(find.text('GIF'), findsOneWidget);
      expect(find.byIcon(Icons.emoji_emotions_outlined), findsOneWidget);
      expect(find.byIcon(Icons.access_time), findsOneWidget);
      expect(find.byIcon(Icons.storefront_outlined), findsOneWidget);
    });

    testWidgets('Chạm một ô → gọi onSelect với id của ô đó', (tester) async {
      final selected = <String>[];
      await pumpStrip(tester, onSelect: selected.add);

      await tester.tap(find.byIcon(Icons.access_time));
      await tester.pump();

      expect(selected, ['sticker:recent']);
    });

    testWidgets('Chạm nút kho sticker → gọi onOpenStore', (tester) async {
      var opened = 0;
      await pumpStrip(tester, onOpenStore: () => opened++);

      await tester.tap(find.byIcon(Icons.storefront_outlined));
      await tester.pump();

      expect(opened, 1);
    });

    testWidgets('Ô đang chọn được tô nền nổi bật, ô khác thì không', (
      tester,
    ) async {
      await pumpStrip(tester, activeId: 'emoji');

      Color? cellColor(IconData icon) {
        final container = tester.widget<Container>(
          find
              .ancestor(of: find.byIcon(icon), matching: find.byType(Container))
              .first,
        );
        return (container.decoration as BoxDecoration?)?.color;
      }

      expect(cellColor(Icons.emoji_emotions_outlined), AppColors.selected);
      expect(cellColor(Icons.access_time), Colors.transparent);
    });

    testWidgets('Ô đang chọn được đánh dấu selected cho trình đọc màn hình', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpStrip(tester, activeId: 'emoji');

      expect(
        tester.getSemantics(find.byIcon(Icons.emoji_emotions_outlined)),
        matchesSemantics(
          label: 'Emoji',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      handle.dispose();
    });
  });
}
