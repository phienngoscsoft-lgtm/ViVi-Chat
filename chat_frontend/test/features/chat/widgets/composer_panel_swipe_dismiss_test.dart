import 'package:chat_frontend/core/theme/app_icons.dart';
import 'package:chat_frontend/features/chat/widgets/composer_more_panel.dart';
import 'package:chat_frontend/features/chat/widgets/message_composer.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Vuốt đóng panel chỉ có trên bố cục điện thoại.
final _phonePlatforms = TargetPlatformVariant(<TargetPlatform>{
  TargetPlatform.android,
  TargetPlatform.iOS,
});

void main() {
  Future<void> pumpComposer(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    GlobalKey<MessageComposerState>? key,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Column(
              children: [
                const Spacer(),
                MessageComposer(
                  key: key,
                  onSend:
                      (_, [_ = const [], _ = const [], _ = false, _]) async {},
                  enabled: true,
                  onPickSticker: (_) {},
                  onCreatePoll: () {},
                  onCreateNote: () {},
                  onPickContact: () {},
                  onPickFile: () {},
                  onShareLocation: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('Vuốt xuống trên lưới tiện ích → lưới đóng lại', (tester) async {
    await pumpComposer(tester);
    await tester.tap(find.byIcon(AppIcons.more));
    await tester.pumpAndSettle();
    expect(find.byType(ComposerMorePanel), findsOneWidget);

    await tester.timedDrag(
      find.byType(ComposerMorePanel),
      const Offset(0, 200),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ComposerMorePanel), findsNothing);
  }, variant: _phonePlatforms);

  testWidgets(
    'Vuốt xuống bắt đầu ngay trên một ô tiện ích → lưới vẫn đóng',
    (tester) async {
      await pumpComposer(tester);
      await tester.tap(find.byIcon(AppIcons.more));
      await tester.pumpAndSettle();

      await tester.timedDrag(
        find.text('Bình chọn'),
        const Offset(0, 90),
        const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ComposerMorePanel), findsNothing);
    },
    variant: _phonePlatforms,
  );

  testWidgets(
    'Vuốt hơi chéo (ngón tay thật ít khi thẳng) → lưới vẫn đóng',
    (tester) async {
      await pumpComposer(tester);
      await tester.tap(find.byIcon(AppIcons.more));
      await tester.pumpAndSettle();

      await tester.timedDrag(
        find.byType(ComposerMorePanel),
        const Offset(18, 90),
        const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ComposerMorePanel), findsNothing);
    },
    variant: _phonePlatforms,
  );

  testWidgets(
    'Bố cục máy tính → không báo chiều cao panel (bảng chọn là popover riêng)',
    (tester) async {
      final composerKey = GlobalKey<MessageComposerState>();
      await pumpComposer(tester, size: const Size(1400, 900), key: composerKey);

      await tester.tap(find.byIcon(AppIcons.textFormat));
      await tester.pumpAndSettle();

      expect(composerKey.currentState!.openPanelHeight, 0);
    },
  );
}
