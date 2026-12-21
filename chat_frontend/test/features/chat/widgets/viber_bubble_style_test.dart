import 'package:chat_frontend/core/theme/app_colors.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Bong bóng kiểu Viber: tin chữ của mình nền màu thương hiệu đặc, chữ trắng;
/// tin người khác nền trắng, không viền (nổi trên nền chat xám ấm).
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  const messageText = 'xin chào';

  MessageBubble buildBubble({
    required bool isMe,
    bool isRoom = false,
    bool isRecalled = false,
  }) => MessageBubble(
    text: messageText,
    timestamp: DateTime(2026, 8, 5, 9, 15),
    isMe: isMe,
    isRoom: isRoom,
    isRecalled: isRecalled,
    isClusterHead: true,
    isClusterTail: true,
    isLastFromMe: isMe,
    senderHeaderName: isRoom && !isMe ? 'Alice' : null,
  );

  /// Khung bubble là Container duy nhất có góc dưới bo 16 (góc trên phía
  /// người gửi của tin đầu cụm vuông kiểu Viber).
  BoxDecoration bubbleDecoration(WidgetTester tester) {
    final decorated = tester
        .widgetList<Container>(find.byType(Container))
        .map((container) => container.decoration)
        .whereType<BoxDecoration>()
        .where(
          (decoration) =>
              decoration.borderRadius is BorderRadius &&
              (decoration.borderRadius! as BorderRadius).bottomLeft ==
                  const Radius.circular(16),
        )
        .toList();
    expect(decorated, hasLength(1), reason: 'chỉ một khung bubble được vẽ');
    return decorated.single;
  }

  /// Màu của đoạn chữ chứa nội dung tin.
  Color? bodyTextColor(WidgetTester tester) {
    Color? found;
    for (final richText in tester.widgetList<RichText>(find.byType(RichText))) {
      richText.text.visitChildren((span) {
        if (span is TextSpan && (span.text ?? '').contains(messageText)) {
          found ??= span.style?.color;
          return false;
        }
        return true;
      });
    }
    return found;
  }

  testWidgets('Tin chữ của mình → nền màu thương hiệu đặc, không viền', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(buildBubble(isMe: true)));

    final decoration = bubbleDecoration(tester);
    expect(decoration.color, AppColors.bubbleMeSolid);
    expect(decoration.border, isNull);
  });

  testWidgets('Tin chữ của mình → chữ trắng', (tester) async {
    await tester.pumpWidget(wrap(buildBubble(isMe: true)));

    expect(bodyTextColor(tester), AppColors.onBubbleMeSolid);
  });

  testWidgets('Tin người khác trong DM → nền trắng, không viền, chữ tối', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(buildBubble(isMe: false)));

    final decoration = bubbleDecoration(tester);
    expect(decoration.color, AppColors.bubblePeer);
    expect(decoration.border, isNull);
    expect(bodyTextColor(tester), AppColors.textPrimary);
  });

  testWidgets('Tin người khác trong nhóm → nền trắng, không viền', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(buildBubble(isMe: false, isRoom: true)));

    final decoration = bubbleDecoration(tester);
    expect(decoration.color, AppColors.bubblePeer);
    expect(decoration.border, isNull);
  });

  testWidgets('Tin của mình đã thu hồi → giữ bong bóng nhạt có viền', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(buildBubble(isMe: true, isRecalled: true)));

    final decoration = bubbleDecoration(tester);
    expect(decoration.color, AppColors.bubbleMe);
    expect((decoration.border! as Border).top.color, AppColors.bubbleMeBorder);
  });
}
