import 'package:chat_frontend/core/theme/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/chat/info/widgets/info_section.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  group('InfoSection — Feature 013 panel section card', () {
    testWidgets('Khi expanded=true render child + chevron up', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: InfoSection(
              title: 'Ảnh/Video',
              icon: Icons.photo_library_outlined,
              expanded: true,
              onToggle: () {},
              child: const Text('CHILD_CONTENT'),
            ),
          ),
        ),
      );

      expect(find.text('Ảnh/Video'), findsOneWidget);
      expect(find.text('CHILD_CONTENT'), findsOneWidget);
      expect(find.byIcon(AppIcons.collapse), findsOneWidget);
      expect(find.byIcon(AppIcons.expand), findsNothing);
    });

    testWidgets('Khi expanded=false ẩn child + chevron down', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: InfoSection(
              title: 'File',
              icon: Icons.insert_drive_file_outlined,
              expanded: false,
              onToggle: () {},
              child: const Text('CHILD_CONTENT'),
            ),
          ),
        ),
      );

      expect(find.text('File'), findsOneWidget);
      expect(find.text('CHILD_CONTENT'), findsNothing);
      expect(find.byIcon(AppIcons.expand), findsOneWidget);
    });

    testWidgets('Tap header gọi onToggle', (tester) async {
      var toggleCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: InfoSection(
              title: 'Link',
              icon: Icons.link,
              expanded: true,
              onToggle: () => toggleCount++,
              child: const SizedBox.shrink(),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Link'));
      await tester.pump();

      expect(toggleCount, 1);
    });
  });
}
