import 'package:chat_frontend/features/chat/widgets/emoji_image.dart';
import 'package:chat_frontend/features/chat/widgets/quick_like_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  Future<void> pumpButton(
    WidgetTester tester, {
    VoidCallback? onTap,
    Duration throttle = const Duration(seconds: 2),
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Center(
            child: QuickLikeButton(onTap: onTap, throttle: throttle),
          ),
        ),
      ),
    );
  }

  group('Render & enable state', () {
    testWidgets('Hiển thị emoji 👍 (Fluent UI Emoji image) trong mọi state', (
      tester,
    ) async {
      await pumpButton(tester, onTap: () {});
      expect(
        find.byWidgetPredicate((w) => w is EmojiImage && w.emoji == '👍'),
        findsOneWidget,
      );
    });

    testWidgets('Khung chạm vuông 48×48 — bằng IconButton cạnh nó', (
      tester,
    ) async {
      // Cụm cuối composer: [IconButton emoji] + [QuickLikeButton]. Lệch chiều
      // cao giữa hai nút làm 👍 nằm cao/thấp hơn mặt cười.
      await pumpButton(tester, onTap: () {});
      expect(tester.getSize(find.byType(QuickLikeButton)), const Size(48, 48));
    });

    testWidgets('onTap=null → tap không bắn callback', (tester) async {
      var tapped = 0;
      await pumpButton(tester, onTap: null);
      await tester.tap(find.byType(QuickLikeButton));
      await tester.pump();
      expect(tapped, 0);
    });
  });

  group('Tap behavior', () {
    testWidgets('Tap 1 lần → gọi onTap', (tester) async {
      var tapped = 0;
      await pumpButton(tester, onTap: () => tapped++);
      await tester.tap(find.byType(QuickLikeButton));
      await tester.pump();
      expect(tapped, 1);
    });

    testWidgets('Tap liên tiếp trong cửa sổ throttle → chỉ gọi onTap 1 lần', (
      tester,
    ) async {
      var tapped = 0;
      await pumpButton(
        tester,
        onTap: () => tapped++,
        throttle: const Duration(milliseconds: 500),
      );
      await tester.tap(find.byType(QuickLikeButton));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byType(QuickLikeButton));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byType(QuickLikeButton));
      await tester.pumpAndSettle();
      expect(tapped, 1);
    });

    testWidgets('Sau khi qua cửa sổ throttle → tap được tính lại', (
      tester,
    ) async {
      var tapped = 0;
      await pumpButton(
        tester,
        onTap: () => tapped++,
        throttle: const Duration(milliseconds: 50),
      );
      await tester.tap(find.byType(QuickLikeButton));
      await tester.pumpAndSettle();
      // Throttle so với DateTime.now() (wall clock) — phải chờ thật sự ngoài
      // FakeAsync của tester bằng runAsync; tester.pump() chỉ advance frame
      // time, không advance wall clock.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.tap(find.byType(QuickLikeButton));
      await tester.pumpAndSettle();
      expect(tapped, 2);
    });
  });
}
