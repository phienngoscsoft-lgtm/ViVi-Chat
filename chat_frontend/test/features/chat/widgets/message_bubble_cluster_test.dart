import 'package:chat_frontend/core/theme/app_colors.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Widget test cho cách bubble gói thông tin theo kiểu Zalo:
///
/// ```
///   ┌──────────────────────────┐
///   │  Chú Thường              │  ← tên người gửi NẰM TRONG khung (nhóm)
///   │  ở app android ...       │
///   │  22:21                   │  ← giờ chỉ ở tin CUỐI cụm
///   └──────────────────────────┘
/// ```
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  MessageBubble buildBubble({
    String text = 'ở app android không ẩn được bàn phím',
    bool isMe = false,
    bool isClusterHead = true,
    bool isClusterTail = true,
    String? senderHeaderName,
    bool isPinned = false,
  }) => MessageBubble(
    text: text,
    timestamp: DateTime(2026, 7, 29, 22, 21),
    isMe: isMe,
    isClusterHead: isClusterHead,
    isClusterTail: isClusterTail,
    isLastFromMe: false,
    senderHeaderName: senderHeaderName,
    isPinned: isPinned,
  );

  /// Khung bubble = Container có `decoration` gần nhất bao quanh dòng giờ.
  Finder bubbleFrame() => find
      .ancestor(
        of: find.text('22:21'),
        matching: find.byWidgetPredicate(
          (w) => w is Container && w.decoration is BoxDecoration,
        ),
      )
      .first;

  group('Giờ gửi trong cụm tin nhắn', () {
    testWidgets('Tin cuối cụm → hiện giờ', (tester) async {
      await tester.pumpWidget(wrap(buildBubble()));

      expect(find.text('22:21'), findsOneWidget);
    });

    testWidgets('Tin giữa cụm → vẫn hiện giờ (kiểu Viber)', (tester) async {
      await tester.pumpWidget(wrap(buildBubble(isClusterTail: false)));

      expect(find.text('22:21'), findsOneWidget);
    });

    testWidgets('Tin giữa cụm được ghim → hiện cả icon ghim và giờ', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(buildBubble(isClusterTail: false, isPinned: true)),
      );

      expect(find.byIcon(Icons.push_pin), findsOneWidget);
      expect(find.text('22:21'), findsOneWidget);
    });
  });

  group('Tên người gửi trong nhóm', () {
    testWidgets('Tin nhóm có khung → tên, nội dung, giờ nằm chung một khung', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(buildBubble(senderHeaderName: 'Chú Thường')),
      );

      final frame = tester.getRect(bubbleFrame());
      final name = tester.getRect(find.text('Chú Thường'));
      final time = tester.getRect(find.text('22:21'));

      expect(
        frame.contains(name.topLeft) && frame.contains(name.bottomRight),
        isTrue,
        reason: 'tên người gửi phải nằm trọn trong khung bubble',
      );
      expect(
        frame.contains(time.topLeft) && frame.contains(time.bottomRight),
        isTrue,
        reason: 'giờ phải nằm trọn trong khung bubble',
      );
    });

    testWidgets(
      'Tên người gửi hiện màu chính (kiểu Viber), không đậm như nội dung',
      (tester) async {
        await tester.pumpWidget(
          wrap(buildBubble(senderHeaderName: 'Chú Thường')),
        );

        final style = tester.widget<Text>(find.text('Chú Thường')).style!;
        expect(style.color, AppColors.brandBlue);
        expect(style.fontWeight, FontWeight.w500);
      },
    );

    testWidgets('Tin nhóm không phải đầu cụm → không lặp lại tên', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(buildBubble(senderHeaderName: 'Chú Thường', isClusterHead: false)),
      );

      expect(find.text('Chú Thường'), findsNothing);
    });
  });

  group('Padding khung bubble', () {
    testWidgets('Giờ được tính như một dòng nội dung → chừa lề đáy đủ rộng', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(buildBubble()));

      final frame = tester.getRect(bubbleFrame());
      final time = tester.getRect(find.text('22:21'));

      expect(frame.bottom - time.bottom, greaterThanOrEqualTo(8.0));
      expect(time.left - frame.left, greaterThanOrEqualTo(12.0));
    });
  });
}
