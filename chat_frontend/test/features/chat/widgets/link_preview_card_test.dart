import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/models/link_preview.dart';
import 'package:chat_frontend/features/chat/widgets/link_preview_card.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  group('LinkPreviewCard — Feature 017', () {
    testWidgets('Render đủ 4 phần khi có metadata đầy đủ', (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const preview = LinkPreview(
        url: 'https://kouji-samurai-construction.greentomatoes.online/',
        title: 'Kouji Samurai',
        description: 'Construction theme',
        imageUrl: 'https://example.com/img.jpg',
        siteName: 'Themeforest',
      );

      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(body: LinkPreviewCard(preview: preview)),
        ),
      );
      // Pump 1 frame; không cần load image thật.
      await tester.pump();

      expect(
        find.text('https://kouji-samurai-construction.greentomatoes.online/'),
        findsOneWidget,
      );
      expect(find.text('Kouji Samurai'), findsOneWidget);
      expect(find.text('Themeforest'), findsOneWidget);
      expect(
        find.text('kouji-samurai-construction.greentomatoes.online'),
        findsOneWidget,
      );
    });

    testWidgets('Chỉ có title — không có image → render placeholder icon', (
      tester,
    ) async {
      const preview = LinkPreview(
        url: 'https://example.com',
        title: 'Plain Page',
      );

      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(body: LinkPreviewCard(preview: preview)),
        ),
      );
      await tester.pump();

      expect(find.text('Plain Page'), findsOneWidget);
      expect(find.text('example.com'), findsOneWidget);
      // Khi không có imageUrl → placeholder Icons.public xuất hiện.
      expect(find.byIcon(Icons.public), findsOneWidget);
    });

    testWidgets('Domain rút từ URL (loại www. prefix)', (tester) async {
      const preview = LinkPreview(
        url: 'https://www.flutter.dev/docs',
        title: 'Docs',
      );

      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(body: LinkPreviewCard(preview: preview)),
        ),
      );
      await tester.pump();

      expect(find.text('flutter.dev'), findsOneWidget);
      // Bảo đảm không có "www.flutter.dev" — đã strip prefix.
      expect(find.text('www.flutter.dev'), findsNothing);
    });
  });
}
