import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Trần chiều rộng bubble. Trên điện thoại, tin nhiều chữ từng kéo hết bề
/// ngang màn khiến tin của mình và của người khác nhìn qua giống hệt nhau —
/// bubble phải chừa lề ở phía đối diện để lề lệch nói lên ai là người gửi.
void main() {
  const longText =
      'Đây là một tin nhắn rất dài để kiểm tra trần chiều rộng của bong bóng '
      'tin nhắn trên điện thoại, dài đủ để tràn nhiều dòng và chạm trần.';

  /// Bubble chiếm trọn bề ngang khung cha (không Center) — đúng như khi nằm
  /// trong danh sách tin nhắn.
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(
      body: Align(alignment: Alignment.topLeft, child: child),
    ),
  );

  MessageBubble buildBubble({required bool isMe}) => MessageBubble(
    text: longText,
    timestamp: DateTime(2026, 9, 21, 10, 15),
    isMe: isMe,
    isClusterHead: true,
    isClusterTail: true,
    isLastFromMe: isMe,
  );

  Rect bubbleRect(WidgetTester tester) => tester.getRect(
    find
        .ancestor(
          of: find.textContaining('tin nhắn rất dài'),
          matching: find.byWidgetPredicate(
            (w) => w is Container && w.decoration is BoxDecoration,
          ),
        )
        .first,
  );

  /// Đặt bề ngang màn + nền tảng. Override nền tảng phải trả về `null` ngay
  /// trong thân test (framework kiểm biến debug trước khi chạy tearDown).
  void useScreen(
    WidgetTester tester, {
    required double width,
    required TargetPlatform platform,
  }) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 900);
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = platform;
  }

  group('Trần chiều rộng bubble trên điện thoại', () {
    testWidgets('Tin dài của người khác → còn lề trống ở mép phải màn', (
      tester,
    ) async {
      // given — màn điện thoại 390dp
      useScreen(tester, width: 390, platform: TargetPlatform.android);

      // when
      await tester.pumpWidget(wrap(buildBubble(isMe: false)));

      // then — bubble không chạm mép phải, chừa khoảng trống thấy rõ
      final bubble = bubbleRect(tester);
      debugDefaultTargetPlatformOverride = null;
      expect(
        390 - bubble.right,
        greaterThan(48),
        reason: 'tin của người khác phải hở lề phải để nhận ra ngay là tin đến',
      );
    });

    testWidgets('Tin dài của mình → còn lề trống ở mép trái màn', (
      tester,
    ) async {
      useScreen(tester, width: 390, platform: TargetPlatform.android);

      await tester.pumpWidget(wrap(buildBubble(isMe: true)));

      final bubble = bubbleRect(tester);
      debugDefaultTargetPlatformOverride = null;
      expect(
        bubble.left,
        greaterThan(48),
        reason: 'tin của mình phải hở lề trái để nhận ra ngay là tin đi',
      );
    });

    testWidgets('Màn càng rộng → trần càng rộng nhưng không vượt 520', (
      tester,
    ) async {
      useScreen(tester, width: 600, platform: TargetPlatform.android);

      await tester.pumpWidget(wrap(buildBubble(isMe: true)));

      final bubble = bubbleRect(tester);
      debugDefaultTargetPlatformOverride = null;
      expect(bubble.width, greaterThan(390));
      expect(bubble.width, lessThanOrEqualTo(520));
    });
  });

  group('Trần chiều rộng bubble trên máy tính', () {
    testWidgets(
      'Khung chat 1100 → bubble chiếm ~3/4 khung, rộng hơn hẳn nửa khung',
      (tester) async {
        // given — khung chat cỡ màn PC thường
        useScreen(tester, width: 1100, platform: TargetPlatform.macOS);

        // when
        await tester.pumpWidget(wrap(buildBubble(isMe: true)));

        // then
        final width = bubbleRect(tester).width;
        debugDefaultTargetPlatformOverride = null;
        expect(
          width,
          greaterThan(1100 / 2 + 100),
          reason: 'tin dài không được bó trong nửa khung chat',
        );
        expect(width, lessThanOrEqualTo(1100 * 0.8));
      },
    );

    testWidgets('Khung chat rất rộng → không vượt trần 760', (tester) async {
      useScreen(tester, width: 2400, platform: TargetPlatform.macOS);

      await tester.pumpWidget(wrap(buildBubble(isMe: true)));

      final width = bubbleRect(tester).width;
      debugDefaultTargetPlatformOverride = null;
      expect(width, lessThanOrEqualTo(760));
    });

    testWidgets('Trần tính theo bề ngang khung chat, không theo cả cửa sổ', (
      tester,
    ) async {
      // given — cửa sổ 1400 nhưng khung chat chỉ 600 (còn danh sách hội
      // thoại bên trái)
      useScreen(tester, width: 1400, platform: TargetPlatform.macOS);

      // when
      await tester.pumpWidget(
        wrap(SizedBox(width: 600, child: buildBubble(isMe: false))),
      );

      // then
      final bubble = bubbleRect(tester);
      debugDefaultTargetPlatformOverride = null;
      expect(
        600 - bubble.right,
        greaterThan(48),
        reason: 'tin đến trong khung chat hẹp vẫn phải hở lề phải',
      );
    });
  });
}
