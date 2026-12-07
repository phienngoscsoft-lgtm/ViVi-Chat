import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/features/chat/widgets/reaction_users_sheet.dart';
import 'package:chat_frontend/features/chat/widgets/reactions_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Danh sách "ai đã thả biểu cảm": hover badge → tooltip tên; chạm badge → mở
/// danh sách đầy đủ kèm emoji của từng người.
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  ReactionUser user(String name, String emoji, {bool isMe = false}) =>
      ReactionUser(
        userId: 'u_$name',
        displayName: name,
        emoji: emoji,
        isMe: isMe,
      );

  MessageBubble buildBubble({
    List<ReactionUser> reactionUsers = const [],
    bool selectionMode = false,
    VoidCallback? onTap,
  }) => MessageBubble(
    text: 'để mai cháu xem',
    timestamp: DateTime(2026, 7, 29, 22, 29),
    isMe: false,
    isClusterHead: true,
    isClusterTail: true,
    isLastFromMe: false,
    reactionEmojis: const ['❤️'],
    reactionCount: reactionUsers.length,
    reactionUsers: reactionUsers,
    selectionMode: selectionMode,
    onTap: onTap,
  );

  group('Tooltip tên người đã thả', () {
    test('Không ai thả → không có tooltip', () {
      expect(reactionUsersTooltip(const []), isNull);
    });

    test('Ít người → liệt kê đủ, mỗi người một dòng', () {
      final tooltip = reactionUsersTooltip([
        user('Bạn', '❤️', isMe: true),
        user('Chú Thường', '❤️'),
      ]);

      expect(tooltip, 'Bạn\nChú Thường');
    });

    test('Quá nhiều người → cắt bớt và ghi số còn lại', () {
      final many = List.generate(9, (i) => user('Người $i', '👍'));

      final tooltip = reactionUsersTooltip(many, maxLines: 6);

      expect(tooltip, endsWith('và 3 người khác'));
      expect('\n'.allMatches(tooltip!).length, 6); // 6 tên + dòng "và N…"
    });

    testWidgets('Badge có người thả → bọc Tooltip mang đúng danh sách tên', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          ReactionsBadge(
            emojis: const ['❤️'],
            totalCount: 2,
            onTap: () {},
            users: [user('Bạn', '❤️', isMe: true), user('Chú Thường', '❤️')],
          ),
        ),
      );

      final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(tooltip.message, 'Bạn\nChú Thường');
    });

    testWidgets('Badge chưa tra được tên → không dựng Tooltip', (tester) async {
      await tester.pumpWidget(
        wrap(ReactionsBadge(emojis: const ['❤️'], totalCount: 1, onTap: () {})),
      );

      expect(find.byType(Tooltip), findsNothing);
    });
  });

  group('Danh sách đầy đủ khi chạm badge', () {
    testWidgets('Chạm badge → mở danh sách kèm số lượt và tên từng người', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          buildBubble(
            reactionUsers: [
              user('Bạn', '❤️', isMe: true),
              user('Chú Thường', '👍'),
            ],
          ),
        ),
      );

      await tester.tap(find.byType(ReactionsBadge));
      await tester.pumpAndSettle();

      expect(find.text('Biểu cảm (2)'), findsOneWidget);
      expect(find.text('Bạn'), findsOneWidget);
      expect(find.text('Chú Thường'), findsOneWidget);
    });

    testWidgets(
      'Đang chọn nhiều tin → chạm badge là chọn tin, không mở danh sách',
      (tester) async {
        var tapped = 0;
        await tester.pumpWidget(
          wrap(
            buildBubble(
              reactionUsers: [user('Chú Thường', '❤️')],
              selectionMode: true,
              onTap: () => tapped++,
            ),
          ),
        );

        await tester.tap(find.byType(ReactionsBadge));
        await tester.pumpAndSettle();

        expect(tapped, 1);
        expect(find.text('Biểu cảm (1)'), findsNothing);
      },
    );
  });
}
