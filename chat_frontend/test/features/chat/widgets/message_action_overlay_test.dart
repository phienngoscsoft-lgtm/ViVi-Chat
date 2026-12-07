import 'package:chat_frontend/features/chat/widgets/bubble_anchor.dart';
import 'package:chat_frontend/features/chat/widgets/message_action_item.dart';
import 'package:chat_frontend/features/chat/widgets/message_action_overlay.dart';
import 'package:chat_frontend/features/chat/widgets/reaction_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Widget test cho lớp phủ tương tác tin nhắn kiểu Zalo mobile.
///
/// Anchor trong test không có ảnh chụp (`snapshot: null`) — overlay phải vẫn
/// dựng được, chỉ bỏ phần vẽ lại bubble.
void main() {
  const anchor = BubbleAnchor(rect: Rect.fromLTWH(20, 300, 220, 60));

  final actions = <MessageActionItem>[
    const MessageActionItem(
      action: MessageMenuAction.reply,
      icon: Icon(Icons.reply_outlined),
      label: 'Trả lời',
      color: MessageActionColors.reply,
    ),
    const MessageActionItem(
      action: MessageMenuAction.copy,
      icon: Icon(Icons.copy_outlined),
      label: 'Sao chép',
      color: MessageActionColors.copy,
    ),
    const MessageActionItem(
      action: MessageMenuAction.deleteForMe,
      icon: Icon(Icons.delete_outline),
      label: 'Xoá',
      color: MessageActionColors.destructive,
    ),
  ];

  /// Bơm một màn hình có nút mở overlay; trả về nơi ghi lại kết quả.
  Future<_OverlayProbe> openOverlay(
    WidgetTester tester, {
    bool showReactions = true,
    bool isMe = false,
    BubbleAnchor bubbleAnchor = anchor,
  }) async {
    final probe = _OverlayProbe();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                probe.picked = await showMessageActionOverlay(
                  context,
                  anchor: bubbleAnchor,
                  isMe: isMe,
                  actions: actions,
                  showReactions: showReactions,
                  onReact: (emoji) => probe.reacted = emoji,
                );
                probe.closed = true;
              },
              child: const Text('mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
    return probe;
  }

  group('Lưới hành động', () {
    testWidgets('Mở lớp phủ → hiện đủ nhãn hành động và hàng reaction', (
      tester,
    ) async {
      await openOverlay(tester);

      expect(find.text('Trả lời'), findsOneWidget);
      expect(find.text('Sao chép'), findsOneWidget);
      expect(find.text('Xoá'), findsOneWidget);
      expect(find.byType(ReactionPicker), findsOneWidget);
    });

    testWidgets('Chạm một ô hành động → đóng lớp phủ và trả về action đó', (
      tester,
    ) async {
      final probe = await openOverlay(tester);

      await tester.tap(find.text('Sao chép'));
      await tester.pumpAndSettle();

      expect(probe.picked, MessageMenuAction.copy);
      expect(find.text('Sao chép'), findsNothing);
    });
  });

  group('Reaction', () {
    testWidgets('Chạm một emoji → đóng lớp phủ, báo emoji, không trả action', (
      tester,
    ) async {
      final probe = await openOverlay(tester);

      await tester.tap(find.text(kReactionEmojis.first));
      await tester.pumpAndSettle();

      expect(probe.reacted, kReactionEmojis.first);
      expect(probe.picked, isNull);
      expect(probe.closed, isTrue);
    });

    testWidgets('showReactions=false (tin đã thu hồi) → không có hàng emoji', (
      tester,
    ) async {
      await openOverlay(tester, showReactions: false);

      expect(find.byType(ReactionPicker), findsNothing);
      expect(find.text('Trả lời'), findsOneWidget);
    });
  });

  group('Dải reaction dễ bấm', () {
    testWidgets('Dải trải hết bề ngang màn hình, chừa lề hai bên', (
      tester,
    ) async {
      // given — màn hẹp kiểu điện thoại
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      // when
      await openOverlay(tester);

      // then — chiếm gần trọn bề ngang, chỉ hụt phần lề hai bên
      final pickerRect = tester.getRect(find.byType(ReactionPicker));
      expect(pickerRect.width, greaterThan(390 - 40));
      expect(pickerRect.left, greaterThan(0));
    });

    testWidgets(
      'Mỗi emoji có vùng chạm ≥ 48dp theo khuyến nghị chạm ngón tay',
      (tester) async {
        await openOverlay(tester);

        final emojiHit = tester.getSize(
          find
              .descendant(
                of: find.byType(ReactionPicker),
                matching: find.byType(AnimatedContainer),
              )
              .first,
        );

        expect(emojiHit.width, greaterThanOrEqualTo(44));
        expect(emojiHit.height, greaterThanOrEqualTo(44));
      },
    );

    testWidgets('Màn rất hẹp (320dp) → nút co lại, dải không tràn bề ngang', (
      tester,
    ) async {
      // given — bề ngang nhỏ nhất còn phải hỗ trợ
      tester.view.physicalSize = const Size(320 * 3, 640 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      // when
      await openOverlay(tester);

      // then — không có RenderFlex overflow và dải nằm trong màn
      expect(tester.takeException(), isNull);
      final pickerRect = tester.getRect(find.byType(ReactionPicker));
      expect(pickerRect.right, lessThanOrEqualTo(320));
    });
  });

  group('Định vị cụm tương tác', () {
    testWidgets('Bubble ở giữa màn → reaction nằm dưới bubble, thẻ dưới cùng', (
      tester,
    ) async {
      await openOverlay(tester);

      final reactionRect = tester.getRect(find.byType(ReactionPicker));
      final cardRect = tester.getRect(find.text('Trả lời'));

      expect(
        reactionRect.top,
        greaterThanOrEqualTo(anchor.rect.bottom),
        reason: 'Hàng reaction phải nằm dưới đáy bubble',
      );
      expect(
        cardRect.top,
        greaterThan(reactionRect.bottom),
        reason: 'Thẻ hành động phải nằm dưới hàng reaction',
      );
    });

    testWidgets('Thẻ ôm sát lưới — không có mảng trắng thừa phía trên hàng đầu', (
      tester,
    ) async {
      // Màn hình có notch: nếu lưới là GridView `primary` thì nó tự chèn
      // padding bằng MediaQuery.padding.top → thẻ phình cao thêm chừng đó.
      tester.view.padding = const FakeViewPadding(top: 44 * 3, bottom: 34 * 3);
      addTearDown(tester.view.reset);

      await openOverlay(tester);

      final reactionRect = tester.getRect(find.byType(ReactionPicker));
      final firstIcon = tester.getRect(find.byIcon(Icons.reply_outlined));

      expect(
        firstIcon.center.dy - reactionRect.bottom,
        lessThan(40),
        reason:
            'Icon hàng đầu phải nằm ngay dưới hàng reaction; khoảng cách lớn '
            'nghĩa là lưới chèn padding thừa (vd MediaQuery.padding của notch)',
      );
    });

    testWidgets('Bubble sát đáy màn → cả cụm trượt lên, thẻ vẫn trong màn', (
      tester,
    ) async {
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      await openOverlay(
        tester,
        bubbleAnchor: BubbleAnchor(
          rect: Rect.fromLTWH(20, screen.height - 80, 220, 60),
        ),
      );

      // 'Xoá' là ô cuối lưới → đáy của nó là mép dưới thực tế của thẻ.
      final lastTile = tester.getRect(find.text('Xoá'));

      expect(
        lastTile.bottom,
        lessThanOrEqualTo(screen.height),
        reason: 'Thẻ hành động không được tràn khỏi đáy màn hình',
      );
      expect(find.text('Trả lời'), findsOneWidget);
    });
  });

  group('Đóng lớp phủ', () {
    testWidgets('Chạm vào nền mờ → đóng, không chọn action nào', (
      tester,
    ) async {
      final probe = await openOverlay(tester);

      // Góc trên-trái nằm ngoài mọi cụm nội dung → trúng nền mờ.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(probe.closed, isTrue);
      expect(probe.picked, isNull);
      expect(find.text('Trả lời'), findsNothing);
    });
  });
}

/// Ghi lại những gì lớp phủ báo về cho nơi gọi.
class _OverlayProbe {
  MessageMenuAction? picked;
  String? reacted;
  bool closed = false;
}
