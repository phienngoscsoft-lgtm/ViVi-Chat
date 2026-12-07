import 'package:chat_frontend/features/chat/widgets/conversation_swipe_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Vuốt trái một dòng hội thoại để lộ hàng nút (tham chiếu Zalo/iOS). Điểm quan
/// trọng nhất được khoá ở đây: nút phá hủy nằm GIỮA, và không có thao tác nào
/// kích hoạt được chỉ bằng cử chỉ vuốt.
void main() {
  /// Dựng danh sách 2 dòng để kiểm tra cả hành vi "chỉ một panel mở".
  Future<void> pumpRows(
    WidgetTester tester, {
    required List<String> pressed,
    VoidCallback? onRowTap,
  }) async {
    SwipeAction action(String label, Color color) => SwipeAction(
      icon: Icons.circle,
      label: label,
      background: color,
      onPressed: () => pressed.add(label),
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          // stretch để dòng chiếm hết bề ngang như khi nằm trong ListView thật —
          // nếu không, dòng co lại bằng bề rộng chữ và phép đo trượt sẽ sai.
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final row in ['A', 'B'])
                ConversationSwipeActions(
                  panelKey: row,
                  actions: [
                    action('Thêm-$row', SwipeActionColors.neutral),
                    action('Xóa-$row', SwipeActionColors.destructive),
                    action('Chưa đọc-$row', SwipeActionColors.safe),
                  ],
                  child: GestureDetector(
                    onTap: onRowTap,
                    child: Container(
                      height: 72,
                      color: Colors.white,
                      alignment: Alignment.centerLeft,
                      child: Text('Hội thoại $row'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> openPanel(WidgetTester tester, String rowLabel) async {
    await tester.fling(
      find.text('Hội thoại $rowLabel'),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
  }

  group('Mở và đóng panel', () {
    testWidgets('Vuốt trái → lộ đủ 3 nút theo thứ tự Thêm → Xóa → Chưa đọc', (
      tester,
    ) async {
      final pressed = <String>[];
      await pumpRows(tester, pressed: pressed);

      await openPanel(tester, 'A');

      // Nút phá hủy phải nằm GIỮA để vuốt hụt không chạm vào nó.
      final moreX = tester.getCenter(find.text('Thêm-A')).dx;
      final deleteX = tester.getCenter(find.text('Xóa-A')).dx;
      final unreadX = tester.getCenter(find.text('Chưa đọc-A')).dx;
      expect(
        moreX < deleteX && deleteX < unreadX,
        isTrue,
        reason: 'Xóa nằm giữa, hành động an toàn ở ngoài cùng phải',
      );
    });

    testWidgets('Chưa vuốt → cử chỉ không tự kích hoạt hành động nào', (
      tester,
    ) async {
      final pressed = <String>[];
      await pumpRows(tester, pressed: pressed);

      await tester.pumpAndSettle();

      expect(pressed, isEmpty);
    });

    testWidgets('Vuốt mạnh hết cỡ vẫn KHÔNG kích hoạt nút ngoài cùng', (
      tester,
    ) async {
      // given / when — fling rất mạnh, kiểu người dùng vuốt quá đà
      final pressed = <String>[];
      await pumpRows(tester, pressed: pressed);
      await tester.fling(find.text('Hội thoại A'), const Offset(-800, 0), 3000);
      await tester.pumpAndSettle();

      // then — panel mở nhưng chưa hành động gì; phải bấm nút mới chạy
      expect(find.text('Xóa-A'), findsOneWidget);
      expect(
        pressed,
        isEmpty,
        reason: 'không có vuốt-mạnh-để-kích-hoạt, tránh xóa nhầm',
      );
    });

    testWidgets('Mở panel dòng B → panel dòng A tự đóng', (tester) async {
      final pressed = <String>[];
      await pumpRows(tester, pressed: pressed);

      await openPanel(tester, 'A');
      final openedOffsetA = tester.getTopLeft(find.text('Hội thoại A')).dx;

      await openPanel(tester, 'B');

      expect(
        tester.getTopLeft(find.text('Hội thoại A')).dx,
        greaterThan(openedOffsetA),
        reason: 'dòng A phải trượt về chỗ cũ khi dòng B mở',
      );
    });
  });

  group('Bấm nút', () {
    testWidgets('Bấm Xóa → gọi đúng callback của nút đó', (tester) async {
      final pressed = <String>[];
      await pumpRows(tester, pressed: pressed);
      await openPanel(tester, 'A');

      await tester.tap(find.text('Xóa-A'));
      await tester.pumpAndSettle();

      expect(pressed, ['Xóa-A']);
    });

    testWidgets('Bấm Chưa đọc → panel đóng lại sau khi chạy hành động', (
      tester,
    ) async {
      final pressed = <String>[];
      await pumpRows(tester, pressed: pressed);
      await openPanel(tester, 'A');
      final openedOffset = tester.getTopLeft(find.text('Hội thoại A')).dx;

      await tester.tap(find.text('Chưa đọc-A'));
      await tester.pumpAndSettle();

      expect(pressed, ['Chưa đọc-A']);
      expect(
        tester.getTopLeft(find.text('Hội thoại A')).dx,
        greaterThan(openedOffset),
        reason: 'panel phải đóng trước khi dialog/menu của hành động bật lên',
      );
    });
  });

  group('Chạm vào dòng khi panel đang mở', () {
    testWidgets('Chạm dòng → đóng panel, KHÔNG mở hội thoại', (tester) async {
      // given — panel đang mở
      var rowTaps = 0;
      final pressed = <String>[];
      await pumpRows(tester, pressed: pressed, onRowTap: () => rowTaps++);
      await openPanel(tester, 'A');
      final openedOffset = tester.getTopLeft(find.text('Hội thoại A')).dx;

      // when — chạm vào mép trái dòng, phần duy nhất còn nhìn thấy khi panel mở
      await tester.tapAt(const Offset(20, 36));
      await tester.pumpAndSettle();

      // then — panel đóng và onTap của dòng không chạy
      expect(rowTaps, 0, reason: 'chạm đầu tiên chỉ để đóng panel');
      expect(
        tester.getTopLeft(find.text('Hội thoại A')).dx,
        greaterThan(openedOffset),
      );
    });
  });
}
