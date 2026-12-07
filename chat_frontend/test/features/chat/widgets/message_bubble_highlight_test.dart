import 'package:chat_frontend/core/theme/app_colors.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Khi nhảy tới một tin (kết quả tìm kiếm hoặc thanh ghim), dấu hiệu nhận biết
/// là **dải nền phủ cả hàng** của tin — không phải tô riêng khung bubble. Hàng
/// rộng hết chiều ngang khung chat nên mắt bắt được vị trí ngay cả với tin
/// ngắn nằm sát mép.
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  MessageBubble buildBubble({
    bool isHighlighted = false,
    bool isSelected = false,
  }) => MessageBubble(
    text: 'ok',
    timestamp: DateTime(2026, 7, 31, 9, 15),
    isMe: false,
    isClusterHead: true,
    isClusterTail: true,
    isLastFromMe: false,
    isHighlighted: isHighlighted,
    isSelected: isSelected,
  );

  /// Dải nền của cả hàng = AnimatedContainer ngoài cùng của bubble.
  Color? rowBandColor(WidgetTester tester) {
    final band = tester.widget<AnimatedContainer>(
      find.byType(AnimatedContainer).first,
    );
    final decoration = band.decoration as BoxDecoration?;
    return decoration?.color;
  }

  /// Khung bubble = Container có `decoration` gần nhất bao quanh nội dung tin.
  BoxDecoration bubbleDecoration(WidgetTester tester) {
    final frame = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('ok'),
            matching: find.byWidgetPredicate(
              (w) => w is Container && w.decoration is BoxDecoration,
            ),
          )
          .first,
    );
    return frame.decoration! as BoxDecoration;
  }

  group('Dải highlight khi nhảy tới tin nhắn', () {
    testWidgets('isHighlighted=true → cả hàng phủ nền vàng nhạt', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(buildBubble(isHighlighted: true)));
      await tester.pumpAndSettle();

      expect(rowBandColor(tester), AppColors.jumpHighlightBand);
    });

    testWidgets('isHighlighted=false → hàng trong suốt', (tester) async {
      await tester.pumpWidget(wrap(buildBubble()));
      await tester.pumpAndSettle();

      expect(rowBandColor(tester), Colors.transparent);
    });

    testWidgets('Highlight KHÔNG đổi màu nền và viền của riêng bubble', (
      tester,
    ) async {
      // given — cùng một tin, chỉ khác cờ highlight
      await tester.pumpWidget(wrap(buildBubble()));
      await tester.pumpAndSettle();
      final normal = bubbleDecoration(tester);

      // when
      await tester.pumpWidget(wrap(buildBubble(isHighlighted: true)));
      await tester.pumpAndSettle();
      final highlighted = bubbleDecoration(tester);

      // then — bubble giữ nguyên diện mạo, chỉ dải hàng đổi
      expect(highlighted.color, normal.color);
      expect(highlighted.border, normal.border);
    });

    testWidgets('Vừa chọn vừa highlight → dải highlight thắng', (tester) async {
      await tester.pumpWidget(
        wrap(buildBubble(isHighlighted: true, isSelected: true)),
      );
      await tester.pumpAndSettle();

      expect(rowBandColor(tester), AppColors.jumpHighlightBand);
    });
  });
}
