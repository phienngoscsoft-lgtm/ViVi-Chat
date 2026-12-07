import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/chat/widgets/bubble_anchor.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Bôi đen một phần chữ trong bubble rồi Ctrl/⌘+C — hành vi Zalo PC.
/// Chỉ bật ở layout rộng; mobile giữ long-press cho lớp phủ hành động tin nhắn.
void main() {
  const wideWidth = 1200.0;
  const narrowWidth = 400.0;

  Widget wrap(Widget child, {required double width}) => ProviderScope(
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: MediaQuery(
        data: MediaQueryData(size: Size(width, 800)),
        child: Scaffold(
          body: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );

  MessageBubble buildTextBubble({
    void Function(BubbleAnchor)? onLongPressAt,
    String text = 'nội dung cần bôi đen',
  }) => MessageBubble(
    text: text,
    timestamp: DateTime(2026, 8, 6, 10, 30),
    isMe: false,
    isClusterHead: true,
    isClusterTail: true,
    isLastFromMe: false,
    onLongPressAt: onLongPressAt,
  );

  group('Bôi đen chữ trong bubble tin nhắn', () {
    testWidgets('Layout rộng (PC) → chữ nằm trong vùng chọn được', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(buildTextBubble(), width: wideWidth));
      await tester.pumpAndSettle();

      final textInSelection = find.descendant(
        of: find.byType(SelectionArea),
        matching: find.byType(Text),
      );
      expect(
        textInSelection,
        findsWidgets,
        reason: 'nội dung tin nhắn phải bọc trong SelectionArea để bôi đen',
      );
    });

    testWidgets(
      'Layout hẹp (mobile) → KHÔNG bọc vùng chọn, nhường long-press',
      (tester) async {
        await tester.pumpWidget(wrap(buildTextBubble(), width: narrowWidth));
        await tester.pumpAndSettle();

        expect(find.byType(SelectionArea), findsNothing);
        expect(find.text('nội dung cần bôi đen'), findsOneWidget);
      },
    );

    testWidgets('Kéo chuột qua chữ rồi copy → clipboard nhận đoạn đã bôi đen', (
      tester,
    ) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      await tester.pumpWidget(wrap(buildTextBubble(), width: wideWidth));
      await tester.pumpAndSettle();

      // given — con trỏ đặt ở góc trên trái dòng chữ
      final text = find.text('nội dung cần bôi đen');
      final gesture = await tester.startGesture(
        tester.getTopLeft(text),
        kind: PointerDeviceKind.mouse,
      );
      addTearDown(gesture.removePointer);

      // when — kéo hết dòng rồi copy như khi bấm Ctrl/⌘+C
      await gesture.moveTo(tester.getBottomRight(text));
      await gesture.up();
      await tester.pump();
      tester
          .state<SelectableRegionState>(find.byType(SelectableRegion))
          .copySelection(SelectionChangedCause.keyboard);
      await tester.pumpAndSettle();

      // then
      expect(
        copied,
        'nội dung cần bôi đen',
        reason: 'kéo chuột qua chữ phải tạo vùng bôi đen sao chép được',
      );
    });

    testWidgets('Chuột phải vào chữ ở layout rộng → vẫn mở menu tin nhắn', (
      tester,
    ) async {
      // Vùng chọn thắng gesture arena trước GestureDetector của bubble, nên
      // chuột phải phải được chuyển tiếp thủ công (xem SelectableMessageText).
      BubbleAnchor? opened;
      await tester.pumpWidget(
        wrap(
          buildTextBubble(onLongPressAt: (anchor) => opened = anchor),
          width: wideWidth,
        ),
      );
      await tester.pumpAndSettle();

      final at = tester.getCenter(find.text('nội dung cần bôi đen'));
      final gesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.downWithCustomEvent(
        at,
        PointerDownEvent(position: at, buttons: kSecondaryMouseButton),
      );
      await tester.pumpAndSettle();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(opened, isNotNull, reason: 'menu tin nhắn phải mở tại con trỏ');
    });
  });
}
