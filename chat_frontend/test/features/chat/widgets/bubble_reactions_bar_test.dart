import 'package:chat_frontend/features/chat/widgets/emoji_image.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_sticker.dart';
import 'package:chat_frontend/features/chat/widgets/reaction_picker.dart';
import 'package:chat_frontend/features/chat/widgets/reactions_badge.dart';
import 'package:chat_frontend/core/theme/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Widget test cho cụm reaction dán mép bubble (kiểu Zalo): badge emoji + số,
/// kèm nút 👍 thả nhanh, vắt qua mép dưới-phải bubble.
///
/// ```
///   ┌──────────────────────┐
///   │  để mai cháu xem     │
///   │  22:29         ❤️1 👍│   ← cụm nằm nửa trong, nửa ngoài mép dưới
///   └────────────────╌╌╌╌╌╌┘
/// ```
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  MessageBubble buildBubble({
    List<String> reactionEmojis = const [],
    int reactionCount = 0,
    bool selectionMode = false,
    ValueChanged<String>? onReactionSelect,
    String text = 'để mai cháu xem',
    String? mySelectedEmoji,
  }) => MessageBubble(
    mySelectedEmoji: mySelectedEmoji,
    text: text,
    timestamp: DateTime(2026, 7, 29, 22, 29),
    isMe: true,
    isClusterHead: true,
    isClusterTail: true,
    isLastFromMe: false,
    reactionEmojis: reactionEmojis,
    reactionCount: reactionCount,
    selectionMode: selectionMode,
    onReactionSelect: onReactionSelect,
  );

  _pickerDungChungBoEmojiVoiBadge();
  _pickerNoiDanTuTraiQuaPhai();

  group('Hiển thị cụm reaction', () {
    testWidgets('Tin chưa ai thả → không badge, không nút 👍', (tester) async {
      await tester.pumpWidget(wrap(buildBubble(onReactionSelect: (_) {})));

      expect(find.byType(ReactionsBadge), findsNothing);
      expect(find.byType(ReactionQuickLikeButton), findsNothing);
    });

    testWidgets('Tin đã có reaction → badge kèm số lượt và nút 👍', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          buildBubble(
            reactionEmojis: const ['❤️'],
            reactionCount: 1,
            onReactionSelect: (_) {},
          ),
        ),
      );

      expect(find.byType(ReactionsBadge), findsOneWidget);
      // Số lượt hiện ngay từ lượt đầu tiên, không chờ tới 2 người thả.
      expect(find.text('1'), findsOneWidget);
      expect(find.byType(ReactionQuickLikeButton), findsOneWidget);
    });

    testWidgets('Đang chọn nhiều tin → còn badge, ẩn nút 👍', (tester) async {
      await tester.pumpWidget(
        wrap(
          buildBubble(
            reactionEmojis: const ['❤️'],
            reactionCount: 1,
            selectionMode: true,
            onReactionSelect: (_) {},
          ),
        ),
      );

      expect(find.byType(ReactionsBadge), findsOneWidget);
      expect(find.byType(ReactionQuickLikeButton), findsNothing);
    });
  });

  group('Nhiều loại emoji', () {
    testWidgets('Quá 3 loại emoji → badge chỉ hiện 3, tổng lượt vẫn đủ', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          buildBubble(
            reactionEmojis: const ['❤️', '👍', '😆', '😮', '😢'],
            reactionCount: 9,
            onReactionSelect: (_) {},
          ),
        ),
      );

      final badgeEmojis = find.descendant(
        of: find.byType(ReactionsBadge),
        matching: find.byType(EmojiImage),
      );
      expect(tester.widgetList(badgeEmojis), hasLength(kMaxBadgeEmojis));
      expect(find.text('9'), findsOneWidget);
    });

    testWidgets(
      'Tin rất ngắn + nhiều loại emoji → cụm không bị cắt mất bên trái',
      (tester) async {
        // REGRESSION — bubble hẹp hơn cụm reaction thì Stack (clip mặc định)
        // cắt cụt phần trái của badge, mất luôn emoji đầu tiên.
        await tester.pumpWidget(
          wrap(
            buildBubble(
              text: 'ok',
              reactionEmojis: const ['❤️', '👍', '😆'],
              reactionCount: 3,
              onReactionSelect: (_) {},
            ),
          ),
        );

        final stack = tester.getRect(
          find
              .ancestor(
                of: find.byType(ReactionQuickLikeButton),
                matching: find.byType(Stack),
              )
              .first,
        );
        final badge = tester.getRect(find.byType(ReactionsBadge));

        expect(
          badge.left,
          greaterThanOrEqualTo(stack.left),
          reason: 'badge phải nằm trọn trong bề ngang bubble, không bị cắt',
        );
      },
    );
  });

  group('Tin không có khung bubble (ảnh/sticker)', () {
    testWidgets(
      'Cụm reaction dán lên chính nội dung, không tụt xuống dòng giờ',
      (tester) async {
        // REGRESSION — khung của tin ảnh/sticker trong suốt và dòng giờ nằm dưới
        // nội dung; neo cụm theo đáy khung khiến nó tách hẳn khỏi ảnh.
        await tester.pumpWidget(
          wrap(
            MessageBubble(
              text: '',
              timestamp: DateTime(2026, 7, 29, 15, 2),
              isMe: true,
              isClusterHead: true,
              isClusterTail: true,
              isLastFromMe: false,
              contentType: 'sticker',
              sticker:
                  null, // sticker đã bị xoá → placeholder, không cần network
              reactionEmojis: const ['❤️'],
              reactionCount: 1,
              onReactionSelect: (_) {},
            ),
          ),
        );

        final content = tester.getRect(find.byType(MessageBubbleSticker));
        final bar = tester.getRect(find.byType(ReactionQuickLikeButton));
        final time = tester.getRect(find.text('15:02'));

        // Vắt qua mép dưới nội dung — đúng chỗ nút 👍 đứng lúc chưa ai thả,
        // nên thả xong cụm không nhảy vị trí.
        expect(
          bar.top,
          lessThan(content.bottom),
          reason: 'nửa trên của cụm phải đè lên nội dung',
        );
        expect(
          bar.bottom,
          greaterThan(content.bottom),
          reason: 'nửa dưới của cụm phải ló ra ngoài mép nội dung',
        );
        expect(
          bar.bottom,
          lessThanOrEqualTo(time.top),
          reason: 'cụm không được đè lên dòng giờ',
        );
        expect(bar.right, lessThanOrEqualTo(content.right));
      },
    );
  });

  group('Vị trí cụm so với bubble', () {
    testWidgets('Cụm vắt qua mép dưới bubble và neo về mép phải', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          buildBubble(
            reactionEmojis: const ['❤️'],
            reactionCount: 1,
            onReactionSelect: (_) {},
          ),
        ),
      );

      // Vùng bubble = phần trên của Stack, không tính khoảng chừa cho cụm.
      final stack = tester.getRect(
        find
            .ancestor(
              of: find.byType(ReactionQuickLikeButton),
              matching: find.byType(Stack),
            )
            .first,
      );
      final bar = tester.getRect(find.byType(ReactionQuickLikeButton));
      final bubbleBottom = stack.bottom - kReactionsBarHeight / 2;

      expect(
        bar.top,
        lessThan(bubbleBottom),
        reason: 'nửa trên của cụm phải đè lên bubble',
      );
      expect(
        bar.bottom,
        greaterThan(bubbleBottom),
        reason: 'nửa dưới của cụm phải tràn ra ngoài mép bubble',
      );
      expect(
        bar.right,
        lessThanOrEqualTo(stack.right),
        reason: 'cụm không được tràn ngang ra khỏi bubble',
      );
    });
  });

  group('Thả nhanh', () {
    testWidgets('Chạm nút ♡ → thả tim (như Viber) cho parent', (tester) async {
      final picked = <String>[];
      await tester.pumpWidget(
        wrap(
          buildBubble(
            reactionEmojis: const ['❤️'],
            reactionCount: 1,
            onReactionSelect: picked.add,
          ),
        ),
      );

      await tester.tap(find.byType(ReactionQuickLikeButton));
      await tester.pump();

      expect(picked, [kQuickReactionEmoji]);
    });

    testWidgets('Mình đã thả 😠 → nút mang chính 😠, không còn 👍 nét viền', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          buildBubble(
            reactionEmojis: const ['😠'],
            reactionCount: 1,
            mySelectedEmoji: '😠',
            onReactionSelect: (_) {},
          ),
        ),
      );

      final buttonEmoji = find.descendant(
        of: find.byType(ReactionQuickLikeButton),
        matching: find.byType(EmojiImage),
      );
      expect(buttonEmoji, findsOneWidget);
      expect(tester.widget<EmojiImage>(buttonEmoji).emoji, '😠');
      expect(
        find.descendant(
          of: find.byType(ReactionQuickLikeButton),
          matching: find.byIcon(AppIcons.react),
        ),
        findsNothing,
        reason: 'nút lúc này để gỡ biểu cảm, không phải để thả nhanh 👍',
      );
    });

    testWidgets('Mình đã thả 😠 → chạm nút báo lại 😠 (toggle = gỡ)', (
      tester,
    ) async {
      // Báo đúng emoji đang thả thì toggleMyReaction mới hiểu là gỡ; báo 👍
      // sẽ thành đổi biểu cảm và người dùng mất đường gỡ.
      final picked = <String>[];
      await tester.pumpWidget(
        wrap(
          buildBubble(
            reactionEmojis: const ['😠'],
            reactionCount: 1,
            mySelectedEmoji: '😠',
            onReactionSelect: picked.add,
          ),
        ),
      );

      await tester.tap(find.byType(ReactionQuickLikeButton));
      await tester.pump();

      expect(picked, ['😠']);
    });

    testWidgets('Người khác thả ❤️, mình chưa thả → nút vẫn là 👍 thả nhanh', (
      tester,
    ) async {
      final picked = <String>[];
      await tester.pumpWidget(
        wrap(
          buildBubble(
            reactionEmojis: const ['❤️'],
            reactionCount: 1,
            onReactionSelect: picked.add,
          ),
        ),
      );

      expect(
        find.descendant(
          of: find.byType(ReactionQuickLikeButton),
          matching: find.byIcon(AppIcons.react),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byType(ReactionQuickLikeButton));
      await tester.pump();
      expect(picked, [kQuickReactionEmoji]);
    });

    testWidgets('Chạm sát đáy nút 👍 (phần tràn ngoài bubble) vẫn ăn tap', (
      tester,
    ) async {
      final picked = <String>[];
      await tester.pumpWidget(
        wrap(
          buildBubble(
            reactionEmojis: const ['❤️'],
            reactionCount: 1,
            onReactionSelect: picked.add,
          ),
        ),
      );

      // REGRESSION — nếu cụm được đẩy ra ngoài bằng offset âm thì phần tràn
      // nằm ngoài bounds của Stack và Flutter bỏ qua hit test ở đây.
      final bar = tester.getRect(find.byType(ReactionQuickLikeButton));
      await tester.tapAt(Offset(bar.center.dx, bar.bottom - 2));
      await tester.pump();

      expect(picked, [kQuickReactionEmoji]);
    });
  });
}

/// Picker 6 emoji phải dùng CÙNG bộ hình với badge — nếu không, emoji vừa chọn
/// đổi hình ngay lúc rơi xuống cụm reaction (picker vẽ bằng font hệ điều hành,
/// badge vẽ bằng ảnh Fluent 3D).
void _pickerDungChungBoEmojiVoiBadge() {
  testWidgets('Picker 6 emoji vẽ bằng cùng bộ ảnh với badge', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Center(child: ReactionPicker(onSelect: (_) {})),
        ),
      ),
    );

    expect(find.byType(EmojiImage), findsNWidgets(kReactionEmojis.length));
    for (final emoji in kReactionEmojis) {
      expect(
        find.byWidgetPredicate(
          (w) => w is EmojiImage && w.emoji == emoji,
          description: 'EmojiImage cho $emoji',
        ),
        findsOneWidget,
      );
    }
  });
}

/// Kiểu Zalo: mở picker thì 6 emoji nổi lên lần lượt từ trái qua phải, không
/// bật ra cùng một lúc. Khung pill vẫn phải giữ nguyên kích thước ngay từ
/// frame đầu — nếu nó lớn dần theo emoji thì picker sẽ nhảy chỗ.
void _pickerNoiDanTuTraiQuaPhai() {
  testWidgets('Mở picker → emoji nổi lần lượt, pill không đổi kích thước', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Center(child: ReactionPicker(onSelect: (_) {})),
        ),
      ),
    );

    List<double> opacities() => tester
        .widgetList<Opacity>(
          find.descendant(
            of: find.byType(ReactionPicker),
            matching: find.byType(Opacity),
          ),
        )
        .map((o) => o.opacity)
        .toList();

    final sizeAtStart = tester.getSize(find.byType(ReactionPicker));

    // Giữa chừng màn chào: emoji trái đã nổi, emoji phải còn chìm.
    await tester.pump(const Duration(milliseconds: 60));
    final midway = opacities();
    expect(midway, hasLength(kReactionEmojis.length));
    expect(
      midway.first,
      greaterThan(midway.last),
      reason: 'emoji trái phải nổi trước emoji phải',
    );
    expect(midway.last, equals(0.0), reason: 'emoji cuối chưa tới lượt');
    expect(
      tester.getSize(find.byType(ReactionPicker)),
      sizeAtStart,
      reason: 'chuyển động nằm trong Transform nên pill không đổi kích thước',
    );

    await tester.pumpAndSettle();
    expect(opacities(), everyElement(equals(1.0)));
  });
}
