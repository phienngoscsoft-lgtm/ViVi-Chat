import 'package:chat_frontend/features/chat/widgets/selection_action_bar.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Widget test cho US6 — Multi-select action bar (Copy / Forward / Recall / Delete).
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: child),
  );

  testWidgets('selectedCount=0 → 4 action buttons render nhưng đều disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        SelectionActionBar(
          selectedCount: 0,
          onExit: () {},
          onCopy: () async => '',
          onForward: () {},
          canRecall: false,
          onRecall: () {},
          onDeleteForMe: () {},
        ),
      ),
    );

    // Đếm chip count
    expect(find.text('Đã chọn 0 tin nhắn'), findsOneWidget);

    // 4 action button: copy, share, recall, delete
    final copyBtn = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.copy_outlined),
    );
    final shareBtn = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.reply),
    );
    final recallBtn = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.undo),
    );
    final deleteBtn = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.delete_outline),
    );
    expect(copyBtn.onPressed, isNull, reason: 'count=0 → copy disabled');
    expect(shareBtn.onPressed, isNull, reason: 'count=0 → share disabled');
    expect(recallBtn.onPressed, isNull, reason: 'count=0 → recall disabled');
    expect(deleteBtn.onPressed, isNull, reason: 'count=0 → delete disabled');
  });

  testWidgets(
    'selectedCount=3 nhưng canRecall=false → nút Recall vẫn disabled (tin lẫn của người khác)',
    (tester) async {
      await tester.pumpWidget(
        wrap(
          SelectionActionBar(
            selectedCount: 3,
            onExit: () {},
            onCopy: () async => '',
            onForward: () {},
            canRecall: false,
            onRecall: () {},
            onDeleteForMe: () {},
          ),
        ),
      );

      final recallBtn = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.undo),
      );
      expect(
        recallBtn.onPressed,
        isNull,
        reason: 'canRecall=false → recall disabled dù có chọn tin',
      );
    },
  );

  testWidgets(
    'selectedCount=3 & canRecall=true → tap exit/forward/recall/delete gọi đúng callback',
    (tester) async {
      var exitCalled = false;
      var forwardCalled = false;
      var recallCalled = false;
      var deleteCalled = false;
      await tester.pumpWidget(
        wrap(
          SelectionActionBar(
            selectedCount: 3,
            onExit: () => exitCalled = true,
            onCopy: () async => 'msg1\nmsg2\nmsg3',
            onForward: () => forwardCalled = true,
            canRecall: true,
            onRecall: () => recallCalled = true,
            onDeleteForMe: () => deleteCalled = true,
          ),
        ),
      );

      expect(find.text('Đã chọn 3 tin nhắn'), findsOneWidget);

      // Tap exit (X icon)
      await tester.tap(find.byIcon(Icons.close));
      expect(exitCalled, isTrue);

      // Tap forward
      await tester.tap(find.byIcon(Icons.reply));
      expect(forwardCalled, isTrue);

      // Tap recall
      await tester.tap(find.byIcon(Icons.undo));
      expect(recallCalled, isTrue);

      // Tap delete
      await tester.tap(find.byIcon(Icons.delete_outline));
      expect(deleteCalled, isTrue);
    },
  );
}
