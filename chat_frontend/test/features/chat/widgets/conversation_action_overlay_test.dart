import 'package:chat_frontend/features/chat/widgets/bubble_anchor.dart';
import 'package:chat_frontend/features/chat/widgets/conversation_action_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Lớp phủ nhấn giữ một dòng hội thoại (tham chiếu Zalo): nền mờ + dòng nổi lên
/// + menu ngữ cảnh ngay dưới dòng.
void main() {
  const rowRect = Rect.fromLTWH(0, 200, 400, 72);

  List<ConversationMenuItem> menuItems() => const [
    ConversationMenuItem(
      action: ConversationMenuAction.markUnread,
      icon: Icons.mark_chat_unread_outlined,
      label: 'Đánh dấu chưa đọc',
    ),
    ConversationMenuItem(
      action: ConversationMenuAction.togglePin,
      icon: Icons.push_pin_outlined,
      label: 'Bỏ ghim',
    ),
    ConversationMenuItem(
      action: ConversationMenuAction.delete,
      icon: Icons.delete_outline,
      label: 'Xóa hội thoại',
      isDestructive: true,
    ),
  ];

  /// Mở lớp phủ; trả về danh sách ghi lại kết quả — lớp phủ đóng bất đồng bộ
  /// nên không thể trả thẳng giá trị tại thời điểm mở.
  Future<List<ConversationMenuAction?>> openOverlay(
    WidgetTester tester, {
    Rect rect = rowRect,
    List<ConversationMenuItem>? items,
  }) async {
    final results = <ConversationMenuAction?>[];

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                results.add(
                  await showConversationActionOverlay(
                    context,
                    // snapshot null: test không chụp được ảnh thật, lớp phủ phải
                    // chịu được và chỉ dim nền.
                    anchor: BubbleAnchor(rect: rect),
                    items: items ?? menuItems(),
                  ),
                );
              },
              child: const Text('giữ'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('giữ'));
    await tester.pumpAndSettle();
    expect(
      find.text('Xóa hội thoại'),
      findsOneWidget,
      reason: 'lớp phủ phải mở thì các phép kiểm bên dưới mới có nghĩa',
    );
    return results;
  }

  group('Hiển thị', () {
    testWidgets('Mở lớp phủ → hiện đủ các mục menu', (tester) async {
      await openOverlay(tester);

      expect(find.text('Đánh dấu chưa đọc'), findsOneWidget);
      expect(find.text('Bỏ ghim'), findsOneWidget);
      expect(find.text('Xóa hội thoại'), findsOneWidget);
    });

    testWidgets('Mục Xóa hiển thị màu đỏ để tách khỏi các mục an toàn', (
      tester,
    ) async {
      await openOverlay(tester);

      final deleteText = tester.widget<Text>(find.text('Xóa hội thoại'));
      final pinText = tester.widget<Text>(find.text('Bỏ ghim'));
      expect(deleteText.style?.color, const Color(0xFFFF3B30));
      expect(pinText.style?.color, isNot(const Color(0xFFFF3B30)));
    });

    testWidgets('Menu nằm NGAY DƯỚI dòng được nhấn giữ', (tester) async {
      await openOverlay(tester);

      final menuTop = tester.getTopLeft(find.text('Đánh dấu chưa đọc')).dy;
      expect(
        menuTop,
        greaterThan(rowRect.bottom),
        reason: 'menu phải ở dưới dòng, không che mất dòng đang thao tác',
      );
    });

    testWidgets('Dòng sát đáy màn hình → cụm trượt lên cho menu đủ chỗ', (
      tester,
    ) async {
      // given — dòng nằm gần cuối màn hình 600px của test
      await openOverlay(tester, rect: const Rect.fromLTWH(0, 520, 400, 72));

      // then — menu vẫn nằm trọn trong màn hình
      final menuBottom = tester.getBottomLeft(find.text('Xóa hội thoại')).dy;
      final screenHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(menuBottom, lessThanOrEqualTo(screenHeight));
    });
  });

  group('Chọn hành động', () {
    testWidgets('Chạm một mục → đóng lớp phủ và trả về đúng hành động', (
      tester,
    ) async {
      final results = await openOverlay(tester);

      await tester.tap(find.text('Bỏ ghim'));
      await tester.pumpAndSettle();

      expect(results, [ConversationMenuAction.togglePin]);
      expect(find.text('Bỏ ghim'), findsNothing, reason: 'lớp phủ phải đóng');
    });

    testWidgets('Chạm nền → đóng và trả về null (không chạy hành động nào)', (
      tester,
    ) async {
      final results = await openOverlay(tester);

      // Chạm sát mép trên, xa cả dòng lẫn menu.
      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();

      expect(results, [null]);
      expect(find.text('Xóa hội thoại'), findsNothing);
    });
  });
}
