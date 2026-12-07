import 'package:chat_frontend/core/theme/app_colors.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Viền bubble: trong nhóm, tin của người khác cần đường ranh rõ hơn DM để
/// tách các tin xen kẽ giữa nhiều người gửi. Tin của mình và DM giữ nguyên.
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  MessageBubble buildBubble({required bool isRoom, required bool isMe}) =>
      MessageBubble(
        text: 'xin chào',
        timestamp: DateTime(2026, 8, 5, 9, 15),
        isMe: isMe,
        isRoom: isRoom,
        isClusterHead: true,
        isClusterTail: true,
        isLastFromMe: isMe,
        senderHeaderName: isRoom && !isMe ? 'Alice' : null,
      );

  /// Khung bubble là Container duy nhất có nền + viền + bo góc 12.
  BorderSide bubbleBorderSide(WidgetTester tester) {
    final decorated = tester
        .widgetList<Container>(find.byType(Container))
        .map((container) => container.decoration)
        .whereType<BoxDecoration>()
        .where(
          (decoration) =>
              decoration.border != null &&
              decoration.borderRadius == BorderRadius.circular(12),
        )
        .toList();
    expect(decorated, hasLength(1), reason: 'chỉ một khung bubble được vẽ');
    return (decorated.single.border! as Border).top;
  }

  testWidgets('Nhóm — tin người khác → viền đậm hơn DM, dày 1px', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(buildBubble(isRoom: true, isMe: false)));

    final side = bubbleBorderSide(tester);
    expect(side.color, AppColors.bubbleRoomPeerBorder);
    expect(side.width, 1);
  });

  testWidgets('Nhóm — tin của mình → giữ nguyên viền xanh nhạt', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(buildBubble(isRoom: true, isMe: true)));

    expect(bubbleBorderSide(tester).color, AppColors.bubbleMeBorder);
  });

  testWidgets('DM — tin người khác → giữ nguyên viền xám nhạt', (tester) async {
    await tester.pumpWidget(wrap(buildBubble(isRoom: false, isMe: false)));

    expect(bubbleBorderSide(tester).color, AppColors.bubblePeerBorder);
  });
}
