import 'package:chat_frontend/core/theme/app_colors.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Tin chỉ có emoji ("icon") phải được bọc khung bubble y như tin chữ —
/// icon trần trên nền khung chat trông như rơi ra ngoài tin.
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  MessageBubble buildBubble({required String text, bool isMe = true}) =>
      MessageBubble(
        text: text,
        timestamp: DateTime(2026, 9, 19, 14, 9),
        isMe: isMe,
        isClusterHead: true,
        isClusterTail: true,
        isLastFromMe: isMe,
      );

  /// Khung bubble = Container gần nhất bao quanh dòng giờ có nền + bo góc.
  BoxDecoration frameDecorationOf(WidgetTester tester) {
    final container = tester
        .widgetList<Container>(
          find.ancestor(
            of: find.text('14:09'),
            matching: find.byWidgetPredicate(
              (w) => w is Container && w.decoration is BoxDecoration,
            ),
          ),
        )
        .first;
    return container.decoration! as BoxDecoration;
  }

  group('Khung bubble của tin chỉ có emoji', () {
    testWidgets('Một emoji preset (👍) của mình → vẫn có nền bubble + viền', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(buildBubble(text: '👍')));

      final decoration = frameDecorationOf(tester);
      expect(
        decoration.color,
        AppColors.bubbleMe,
        reason:
            'icon phải nằm trong khung như tin chữ, không để nền trong suốt',
      );
      expect(decoration.border, isNotNull);
    });

    testWidgets('Chuỗi nhiều emoji của người khác → nền bubble của peer', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(buildBubble(text: '😁😭🙂😂', isMe: false)));

      expect(frameDecorationOf(tester).color, AppColors.bubblePeer);
    });
  });
}
