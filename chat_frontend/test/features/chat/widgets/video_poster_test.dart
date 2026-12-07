import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/chat/widgets/video_poster.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Môi trường test không có plugin video_player nên poster không bao giờ có
/// frame → các test dưới verify nhánh "chưa/không decode được": widget giữ
/// placeholder, không ném lỗi, và đổi URL cũng không làm vỡ cây widget.
/// Nhánh thành công (có frame) và refresh URL hết hạn phải smoke bằng tay.
void main() {
  group('VideoPoster — poster video từ frame đầu', () {
    Widget poster(String url, {Color? placeholderColor}) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: SizedBox(
        width: 80,
        height: 80,
        child: placeholderColor == null
            ? VideoPoster(url: url)
            : VideoPoster(url: url, placeholderColor: placeholderColor),
      ),
    );

    testWidgets('Chưa có frame → hiện nền placeholder theo màu truyền vào', (
      tester,
    ) async {
      await tester.pumpWidget(
        poster('https://example.test/v.mp4', placeholderColor: Colors.black87),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final container = tester.widget<Container>(find.byType(Container));
      expect(container.color, Colors.black87);
    });

    testWidgets('Không decode được video → không ném lỗi ra ngoài', (
      tester,
    ) async {
      await tester.pumpWidget(poster('https://example.test/v.mp4'));
      await tester.pump(const Duration(seconds: 1));

      expect(tester.takeException(), isNull);
      expect(find.byType(Container), findsOneWidget);
    });

    testWidgets('Đổi URL → khởi tạo lại poster, không ném lỗi', (tester) async {
      await tester.pumpWidget(poster('https://example.test/v1.mp4'));
      await tester.pump();

      await tester.pumpWidget(poster('https://example.test/v2.mp4'));
      await tester.pump();

      expect(tester.takeException(), isNull);
      final rebuilt = tester.widget<VideoPoster>(find.byType(VideoPoster));
      expect(rebuilt.url, 'https://example.test/v2.mp4');
    });
  });
}
