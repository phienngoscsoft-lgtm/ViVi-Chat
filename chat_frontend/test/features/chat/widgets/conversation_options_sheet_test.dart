import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/features/chat/widgets/conversation_options_sheet.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Bảng "Tùy chọn" mở từ nút Thêm trong hàng vuốt (tham chiếu Zalo). Bốn mục
/// đầu theo đúng thứ tự Zalo; Xóa và Chưa đọc cố ý KHÔNG có vì đã là nút riêng
/// ngay trên hàng vuốt.
void main() {
  ConversationSummary dmConversation({DateTime? mutedUntil}) =>
      ConversationSummary(
        conversationId: 'c_1',
        peer: const UserSummary(
          id: 'u_bob',
          username: 'bob',
          displayName: 'Bob Trần',
        ),
        lastMessage: LastMessagePreview(
          id: 'm_1',
          text: 'chào',
          ts: 1751932800000,
          senderIsMe: false,
        ),
        mutedUntil: mutedUntil,
      );

  ConversationSummary roomConversation() => ConversationSummary(
    conversationId: 'c_room',
    type: 'room',
    name: 'Nhóm dự án',
    lastMessage: LastMessagePreview(
      id: 'm_2',
      text: 'họp lúc 3h',
      ts: 1751932800000,
      senderIsMe: false,
    ),
  );

  /// Mở bảng tùy chọn và trả về danh sách hành động đã được gọi.
  Future<List<String>> openSheet(
    WidgetTester tester, {
    required ConversationSummary conversation,
    bool pinned = false,
    bool isMovedToKhac = false,
  }) async {
    final called = <String>[];

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => ConversationOptionsSheet.show(
                  context,
                  conversation: conversation,
                  pinned: pinned,
                  isMovedToKhac: isMovedToKhac,
                  assignedTagId: null,
                  onTogglePin: () => called.add('pin'),
                  onToggleMoveToKhac: () => called.add('moveToKhac'),
                  onMute: (minutes) => called.add('mute:$minutes'),
                  onHide: () => called.add('hide'),
                  onAssignTag: (tagId) => called.add('tag:$tagId'),
                  onClearHistory: () => called.add('clearHistory'),
                ),
                child: const Text('mở'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    expect(
      find.text('Tùy chọn'),
      findsOneWidget,
      reason: 'bảng phải mở thì các phép kiểm bên dưới mới có nghĩa',
    );
    return called;
  }

  group('Nội dung bảng', () {
    testWidgets(
      'Bốn mục đầu theo đúng thứ tự Zalo: Ghim → Tắt thông báo → Chuyển sang Khác → Ẩn',
      (tester) async {
        await openSheet(tester, conversation: dmConversation());

        final pinY = tester.getCenter(find.text('Ghim hội thoại')).dy;
        final muteY = tester.getCenter(find.text('Tắt thông báo')).dy;
        final moveY = tester.getCenter(find.text('Chuyển sang mục Khác')).dy;
        final hideY = tester.getCenter(find.text('Ẩn cuộc trò chuyện')).dy;

        expect(pinY < muteY && muteY < moveY && moveY < hideY, isTrue);
      },
    );

    testWidgets(
      'KHÔNG có mục Xóa hội thoại và Đánh dấu chưa đọc (đã là nút vuốt)',
      (tester) async {
        await openSheet(tester, conversation: dmConversation());

        expect(find.text('Xóa hội thoại'), findsNothing);
        expect(find.text('Đánh dấu chưa đọc'), findsNothing);
      },
    );

    testWidgets('Hội thoại đã ghim → mục đầu đổi thành Bỏ ghim', (
      tester,
    ) async {
      await openSheet(tester, conversation: dmConversation(), pinned: true);

      expect(find.text('Bỏ ghim'), findsOneWidget);
      expect(find.text('Ghim hội thoại'), findsNothing);
    });

    testWidgets(
      'Đang tắt thông báo → hiện Bật lại thông báo thay cho danh sách thời hạn',
      (tester) async {
        await openSheet(
          tester,
          conversation: dmConversation(
            mutedUntil: DateTime.now().add(const Duration(hours: 2)),
          ),
        );

        expect(find.text('Bật thông báo'), findsOneWidget);
        expect(find.text('Tắt thông báo'), findsNothing);
      },
    );

    testWidgets('DM → có mục Thêm vào nhóm', (tester) async {
      await openSheet(tester, conversation: dmConversation());

      expect(find.text('Thêm vào nhóm'), findsOneWidget);
    });

    testWidgets('Nhóm → KHÔNG có mục Thêm vào nhóm', (tester) async {
      await openSheet(tester, conversation: roomConversation());

      expect(
        find.text('Thêm vào nhóm'),
        findsNothing,
        reason: 'mời vào nhóm chỉ có nghĩa với hội thoại 1-1',
      );
    });
  });

  group('Chạm mục', () {
    testWidgets('Chạm Ghim → gọi callback và đóng bảng', (tester) async {
      final called = await openSheet(tester, conversation: dmConversation());

      await tester.tap(find.text('Ghim hội thoại'));
      await tester.pumpAndSettle();

      expect(called, ['pin']);
      expect(
        find.text('Tùy chọn'),
        findsNothing,
        reason: 'bảng phải đóng để người dùng thấy kết quả trên danh sách',
      );
    });

    testWidgets('Chạm Tắt thông báo → mở bảng con các mốc thời hạn', (
      tester,
    ) async {
      final called = await openSheet(tester, conversation: dmConversation());

      await tester.tap(find.text('Tắt thông báo'));
      await tester.pumpAndSettle();

      expect(find.text('Trong 1 giờ'), findsOneWidget);
      expect(find.text('Trong 4 giờ'), findsOneWidget);
      expect(find.text('Trong 8 giờ'), findsOneWidget);
      expect(called, isEmpty, reason: 'mở bảng con chưa phải là chọn thời hạn');
    });

    testWidgets('Chọn "Trong 1 giờ" ở bảng con → gọi onMute(60)', (
      tester,
    ) async {
      final called = await openSheet(tester, conversation: dmConversation());

      await tester.tap(find.text('Tắt thông báo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trong 1 giờ'));
      await tester.pumpAndSettle();

      expect(called, ['mute:60']);
      // Toast tự tắt sau 2 giây; để timer chạy hết, nếu không framework báo
      // "A Timer is still pending" khi tháo cây widget.
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('Chạm Xóa lịch sử trò chuyện → hỏi xác nhận trước khi chạy', (
      tester,
    ) async {
      // given — người dùng chạm mục xóa lịch sử
      final called = await openSheet(tester, conversation: dmConversation());

      // when — hộp thoại bật lên, người dùng hủy
      await tester.scrollUntilVisible(
        find.text('Xóa lịch sử trò chuyện'),
        100,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Xóa lịch sử trò chuyện'));
      await tester.pumpAndSettle();
      expect(find.text('HỦY'), findsOneWidget);
      await tester.tap(find.text('HỦY'));
      await tester.pumpAndSettle();

      // then — không có gì bị xóa
      expect(called, isEmpty);
    });
  });
}
