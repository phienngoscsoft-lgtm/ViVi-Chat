import 'package:chat_frontend/features/chat/widgets/composer_more_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

Widget _wrap(
  List<ComposerMoreItem> items, {
  double height = 280,
  double textScale = 1,
}) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(
      body: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: SizedBox(
          height: height,
          child: ComposerMorePanel(items: items),
        ),
      ),
    ),
  );
}

List<ComposerMoreItem> _items(int count) => [
  for (var i = 0; i < count; i++)
    ComposerMoreItem(
      icon: Icons.location_on,
      label: 'Chia sẻ danh thiếp $i',
      color: const Color(0xFFF2705B),
      onTap: () {},
    ),
];

/// Chiều cao một ô = chiều cao ô lưới, vì ô phủ kín cell.
double _tileHeight(WidgetTester tester) =>
    tester.getSize(find.byType(InkWell).first).height;

bool _isScrollable(WidgetTester tester) =>
    tester.widget<GridView>(find.byType(GridView)).physics
        is! NeverScrollableScrollPhysics;

void main() {
  testWidgets('Lưới hiển thị nhãn của mọi ô tiện ích được truyền vào', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap([
        ComposerMoreItem(
          icon: Icons.location_on,
          label: 'Vị trí',
          color: const Color(0xFFF2705B),
          onTap: () {},
        ),
        ComposerMoreItem(
          icon: Icons.bar_chart,
          label: 'Bình chọn',
          color: const Color(0xFF21C17A),
          onTap: () {},
        ),
        ComposerMoreItem(
          iconText: 'GIF',
          label: '@GIF',
          color: const Color(0xFF27AE60),
          onTap: () {},
        ),
      ]),
    );

    expect(find.text('Vị trí'), findsOneWidget);
    expect(find.text('Bình chọn'), findsOneWidget);
    expect(find.text('@GIF'), findsOneWidget);
    // Ô ký hiệu chữ hiện đúng chữ trong đĩa tròn thay cho icon.
    expect(find.text('GIF'), findsOneWidget);
    expect(find.byIcon(Icons.location_on), findsOneWidget);
  });

  testWidgets('Chạm một ô → gọi đúng callback của ô đó', (tester) async {
    var tappedLabel = '';
    await tester.pumpWidget(
      _wrap([
        ComposerMoreItem(
          icon: Icons.location_on,
          label: 'Vị trí',
          color: const Color(0xFFF2705B),
          onTap: () => tappedLabel = 'Vị trí',
        ),
        ComposerMoreItem(
          icon: Icons.alarm,
          label: 'Nhắc hẹn',
          color: const Color(0xFFE7395E),
          onTap: () => tappedLabel = 'Nhắc hẹn',
        ),
      ]),
    );

    await tester.tap(find.text('Nhắc hẹn'));
    await tester.pump();

    expect(tappedLabel, 'Nhắc hẹn');
  });

  testWidgets('Lưới 12 ô vừa khung 320 → không cuộn, ô không bị cắt', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_items(12), height: 320));

    expect(_isScrollable(tester), isFalse);
    expect(_tileHeight(tester), greaterThanOrEqualTo(88));
    expect(tester.takeException(), isNull); // không tràn bố cục
  });

  testWidgets('Ít ô → ô giữ tầm cao vừa phải, không kéo dãn đầy khung', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_items(4), height: 320));

    expect(_tileHeight(tester), lessThanOrEqualTo(104));
  });

  testWidgets(
    'Cỡ chữ hệ thống phóng to → lưới chuyển sang cuộn, chữ không bị cắt',
    (tester) async {
      await tester.pumpWidget(_wrap(_items(12), height: 320, textScale: 2));

      expect(_isScrollable(tester), isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
