import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Chế độ chọn nhiều tin: vùng chạm để tick là **cả hàng** của tin, không chỉ
/// riêng khung bubble. Chạm khoảng trống cạnh tin cũng chọn được, và các thẻ
/// đính kèm (file/ảnh/video…) không được nuốt mất cú chạm để mở nội dung.
void main() {
  const rowWidth = 800.0;

  Widget wrap(Widget child) => ProviderScope(
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: SizedBox(width: rowWidth, child: child),
      ),
    ),
  );

  MessageBubble buildBubble({
    required bool selectionMode,
    required VoidCallback onTap,
    Attachment? attachment,
    String contentType = 'text',
  }) => MessageBubble(
    text: 'ok',
    timestamp: DateTime(2026, 7, 31, 9, 15),
    isMe: false,
    isClusterHead: true,
    isClusterTail: true,
    isLastFromMe: false,
    selectionMode: selectionMode,
    attachment: attachment,
    contentType: contentType,
    onTap: onTap,
  );

  /// Điểm nằm trong hàng nhưng NGOÀI bubble: tin của người khác dựa mép trái,
  /// nên mép phải hàng luôn là khoảng trống.
  Offset emptySpaceInRow(WidgetTester tester) {
    final row = tester.getRect(find.byType(MessageBubble));
    return Offset(row.right - 8, row.center.dy);
  }

  group('Chạm để chọn tin trong chế độ chọn nhiều', () {
    testWidgets('Chạm khoảng trống cạnh tin → vẫn tick được tin đó', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        wrap(buildBubble(selectionMode: true, onTap: () => taps++)),
      );
      await tester.pumpAndSettle();

      await tester.tapAt(emptySpaceInRow(tester));
      await tester.pumpAndSettle();

      expect(taps, 1, reason: 'cả hàng phải là vùng chạm khi đang chọn nhiều');
    });

    testWidgets('Chạm đúng khung bubble → tick được tin', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        wrap(buildBubble(selectionMode: true, onTap: () => taps++)),
      );
      await tester.pumpAndSettle();

      // tapAt: nội dung bubble nằm dưới IgnorePointer khi đang chọn nhiều —
      // cú chạm rơi xuống lớp chọn bọc ngoài, đúng như thiết kế.
      await tester.tapAt(tester.getCenter(find.text('ok')));
      await tester.pumpAndSettle();

      expect(taps, 1);
    });

    testWidgets('Tin đính kèm file → chạm thẻ file là tick, không mở file', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        wrap(
          buildBubble(
            selectionMode: true,
            onTap: () => taps++,
            contentType: 'file',
            attachment: const Attachment(
              id: 'att1',
              url: 'https://example/doc.pdf',
              mime: 'application/pdf',
              size: 2048,
              name: 'bao-cao.pdf',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tapAt(tester.getCenter(find.text('bao-cao.pdf')));
      await tester.pumpAndSettle();

      // Thẻ file tự bắt tap để mở/tải; trong chế độ chọn nó phải nhường cú
      // chạm cho lớp chọn (không có dialog/viewer nào mở ra).
      expect(taps, 1);
      expect(find.text('bao-cao.pdf'), findsOneWidget);
    });

    testWidgets('Ngoài chế độ chọn → chạm khoảng trống KHÔNG kích hoạt tick', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        wrap(buildBubble(selectionMode: false, onTap: () => taps++)),
      );
      await tester.pumpAndSettle();

      await tester.tapAt(emptySpaceInRow(tester));
      await tester.pumpAndSettle();

      expect(taps, 0);
    });
  });
}
