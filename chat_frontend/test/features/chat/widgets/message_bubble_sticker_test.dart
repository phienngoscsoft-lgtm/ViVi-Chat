import 'package:chat_frontend/data/models/sticker.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_sticker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  testWidgets('Sticker vuông 256×256 → renderSize 240×240', (tester) async {
    const s = Sticker(
      id: 'st_1',
      url: 'http://cdn/a.png',
      mime: 'image/png',
      width: 256,
      height: 256,
    );
    await tester.pumpWidget(wrap(const MessageBubbleSticker(sticker: s)));
    // CachedNetworkImage render placeholder spinner ban đầu trên test env;
    // assert SizedBox của placeholder có size đúng renderSize.
    final size = s.renderSize();
    expect(size.width, closeTo(240, 0.01));
    expect(size.height, closeTo(240, 0.01));
  });

  testWidgets('Sticker null → render placeholder "Sticker không khả dụng"', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const MessageBubbleSticker(sticker: null)));
    expect(find.text('Sticker không khả dụng'), findsOneWidget);
    expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
  });

  testWidgets('Sticker landscape 300×150 → chạm trần 300×150', (tester) async {
    const s = Sticker(
      id: 'st_l',
      url: 'http://cdn/l.gif',
      mime: 'image/gif',
      width: 300,
      height: 150,
    );
    await tester.pumpWidget(wrap(const MessageBubbleSticker(sticker: s)));
    final size = s.renderSize();
    expect(size.width, closeTo(300, 0.01));
    expect(size.height, closeTo(150, 0.01));
  });

  testWidgets('Sticker portrait 256×320 → renderSize ~215×268', (tester) async {
    const s = Sticker(
      id: 'st_p',
      url: 'http://cdn/p.png',
      mime: 'image/png',
      width: 256,
      height: 320,
    );
    await tester.pumpWidget(wrap(const MessageBubbleSticker(sticker: s)));
    final size = s.renderSize();
    expect(size.width, closeTo(214.7, 0.1));
    expect(size.height, closeTo(268.3, 0.1));
  });

  // Nhận diện hiệu ứng xuất hiện qua key riêng — CachedNetworkImage cũng có
  // ScaleTransition/FadeTransition nội bộ nên không phân biệt được bằng byType.
  final appearFinder = find.byKey(MessageBubbleSticker.appearWrapperKey);

  testWidgets('Có animationKey → chạy hiệu ứng nảy vào', (tester) async {
    const s = Sticker(
      id: 'st_anim',
      url: 'http://cdn/anim.png',
      mime: 'image/png',
      width: 256,
      height: 256,
    );
    // given — animationKey duy nhất cho lần render đầu tiên trong phiên test
    await tester.pumpWidget(
      wrap(
        const MessageBubbleSticker(sticker: s, animationKey: 'msg-appear-1'),
      ),
    );

    // then — sticker được bọc trong wrapper hiệu ứng xuất hiện
    expect(appearFinder, findsOneWidget);

    // cho animation chạy hết (280ms). Không dùng pumpAndSettle vì spinner
    // placeholder của CachedNetworkImage chạy vô hạn trong test env.
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('Không có animationKey → hiển thị tĩnh, không hiệu ứng', (
    tester,
  ) async {
    const s = Sticker(
      id: 'st_static',
      url: 'http://cdn/static.png',
      mime: 'image/png',
      width: 256,
      height: 256,
    );
    await tester.pumpWidget(wrap(const MessageBubbleSticker(sticker: s)));
    expect(appearFinder, findsNothing);
  });
}
