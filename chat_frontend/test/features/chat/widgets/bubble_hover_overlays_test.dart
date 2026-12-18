import 'package:chat_frontend/data/models/appointment.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:chat_frontend/features/chat/widgets/message_hover_actions.dart';
import 'package:chat_frontend/features/chat/widgets/reaction_picker.dart';
import 'package:chat_frontend/features/chat/widgets/reactions_badge.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Widget test cho hai lớp overlay hover trên desktop/web: hàng 3 nút action
/// bám cạnh bubble, và picker 6 emoji bung ra từ nút 👍.
///
/// ```
///        ┌──────────────────┐
///        │  chào            │
///        │  22:29        👍 │  ( • • • )   ← hàng 3 nút, neo mép dưới thẻ
///        └───────────────╌╌╌┘
///              ( 👍 ❤️ 😆 😮 😢 😠 )        ← picker, neo trên nút 👍
/// ```
///
/// Bubble một dòng thấp hơn chiều cao picker nên hai cụm này giẫm lên nhau nếu
/// cùng hiện — test dưới đây khoá hành vi "picker mở thì hàng nút nhường chỗ".
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  /// Tin một dòng — trường hợp hai overlay chồng nhau (bubble cao ~36px, thấp
  /// hơn picker), đúng tình huống người dùng gặp.
  MessageBubble buildBubble({
    List<String> reactionEmojis = const [],
    int reactionCount = 0,
    String? mySelectedEmoji,
  }) => MessageBubble(
    text: 'chào',
    timestamp: DateTime(2026, 7, 29, 22, 29),
    isMe: false,
    isClusterHead: true,
    isClusterTail: true,
    isLastFromMe: false,
    reactionEmojis: reactionEmojis,
    reactionCount: reactionCount,
    mySelectedEmoji: mySelectedEmoji,
    // Ba callback này bật `_canShow` — thiếu một cái là overlay hover không
    // bao giờ hiện.
    onReply: () {},
    onForward: () {},
    onReactionSelect: (_) {},
  );

  /// Con trỏ chuột ảo — hover overlay chỉ phản ứng với pointer kind mouse.
  Future<TestGesture> mouseAt(WidgetTester tester, Offset location) async {
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: location);
    addTearDown(gesture.removePointer);
    return gesture;
  }

  /// Chờ qua `_showDelay` (120ms) rồi settle để toolbar kịp insert.
  Future<void> settleHover(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
  }

  group('Vị trí hàng 3 nút', () {
    testWidgets(
      'Tin nhiều dòng → hàng nút neo mép dưới bubble, không canh giữa',
      (tester) async {
        await tester.pumpWidget(
          wrap(
            MessageBubble(
              text:
                  'Chatgpt vừa có hàng 200K/1 tháng acc cấp mỗi tháng đổi 1 lần '
                  'nick, không duy trì dữ liệu, ai cần thì nhắn nhé, số lượng '
                  'có hạn trong tuần này thôi',
              timestamp: DateTime(2026, 7, 29, 11, 14),
              isMe: false,
              isClusterHead: true,
              isClusterTail: true,
              isLastFromMe: false,
              senderHeaderName: 'Lucifer Trần',
              onReply: () {},
              onForward: () {},
              onReactionSelect: (_) {},
            ),
          ),
        );

        final content = find.textContaining('Chatgpt vừa');
        await mouseAt(tester, tester.getCenter(content));
        await settleHover(tester);

        final bubble = tester.getRect(
          find
              .ancestor(of: content, matching: find.byType(RepaintBoundary))
              .first,
        );
        final row = tester.getRect(find.byType(HoverActionRow));

        expect(
          bubble.height,
          greaterThan(3 * row.height),
          reason:
              'phải là thẻ cao thì mới phân biệt được neo đáy với canh giữa',
        );
        // Nhấc nhẹ khỏi mép dưới (10px) — vẫn nằm trong thẻ, không tụt ra
        // ngoài, và rõ ràng thấp hơn tâm thẻ.
        expect(row.bottom, lessThan(bubble.bottom));
        expect(bubble.bottom - row.bottom, lessThan(row.height));
        expect(row.top, greaterThan(bubble.center.dy));
      },
    );

    testWidgets('Card nhắc hẹn (tin không khung) → nút nhấc cao hơn tin text', (
      tester,
    ) async {
      // Card không có dòng giờ ở đáy để nút bám ngang, nên dùng mức nhấc riêng
      // — sát đáy như tin text thì nút trông rơi ra khỏi thẻ.
      //
      // textScaler 0.8: header card (`NHẮC HẸN … Đã nhắc`) khít đúng 280px với
      // font thật, còn font mặc định của môi trường test rộng hơn nên tràn 7px
      // — tràn giả, không liên quan hành vi đang kiểm.
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(0.8)),
          child: wrap(
            MessageBubble(
              text: '',
              contentType: 'appointment',
              timestamp: DateTime(2026, 7, 5, 10, 57),
              isMe: false,
              isClusterHead: true,
              isClusterTail: true,
              isLastFromMe: false,
              reactionEmojis: const ['👍'],
              reactionCount: 1,
              mySelectedEmoji: '👍',
              appointment: Appointment(
                id: 'a1',
                title: 'mai đi chơi nhé',
                appointmentTime: DateTime(
                  2026,
                  7,
                  5,
                  10,
                  57,
                ).millisecondsSinceEpoch,
                repeatType: 'none',
                status: 'done',
                creatorId: 'u1',
                remindAll: true,
                assigneeIds: const [],
              ),
              onReply: () {},
              onForward: () {},
              onReactionSelect: (_) {},
            ),
          ),
        ),
      );

      final title = find.textContaining('mai đi chơi');
      await mouseAt(tester, tester.getCenter(title));
      await settleHover(tester);

      final card = tester.getRect(
        find.ancestor(of: title, matching: find.byType(RepaintBoundary)).first,
      );
      final row = tester.getRect(find.byType(HoverActionRow));

      expect(
        card.bottom - row.bottom,
        greaterThanOrEqualTo(row.height),
        reason: 'card phải nhấc hẳn lên, không dừng ở mức 10px của tin text',
      );
      expect(
        row.top,
        greaterThan(card.center.dy),
        reason: 'vẫn thuộc nửa dưới thẻ, không trôi lên giữa card',
      );
    });
  });

  group('Overlay bám theo bubble khi cuộn', () {
    /// List cuộn được, bubble cần theo dõi nằm ở đầu danh sách.
    Widget scrollableList(WidgetTester tester) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: ListView(
          children: [
            for (var i = 0; i < 12; i++)
              MessageBubble(
                text: 'tin số $i',
                timestamp: DateTime(2026, 7, 29, 22, 29),
                isMe: false,
                isClusterHead: true,
                isClusterTail: true,
                isLastFromMe: false,
                onReply: () {},
                onForward: () {},
                onReactionSelect: (_) {},
              ),
          ],
        ),
      ),
    );

    testWidgets('Cuộn list → hàng 3 nút và nút 👍 trôi theo thẻ', (
      tester,
    ) async {
      // REGRESSION — overlay từng chốt toạ độ đúng một lần lúc hover, nên khi
      // lăn chuột nó đứng lại giữa màn hình và dính sang tin nhắn khác.
      await tester.pumpWidget(scrollableList(tester));

      final target = find.text('tin số 3');
      await mouseAt(tester, tester.getCenter(target));
      await settleHover(tester);

      final bubbleBefore = tester.getRect(target);
      final rowBefore = tester.getRect(find.byType(HoverActionRow));
      final likeBefore = tester.getRect(find.byType(HoverLikeButton));

      await tester.drag(find.byType(ListView), const Offset(0, -60));
      await tester.pumpAndSettle();

      final bubbleShift = tester.getRect(target).top - bubbleBefore.top;
      expect(bubbleShift, lessThan(-1), reason: 'list phải thực sự cuộn lên');

      expect(
        tester.getRect(find.byType(HoverActionRow)).top - rowBefore.top,
        moreOrLessEquals(bubbleShift, epsilon: 1),
      );
      expect(
        tester.getRect(find.byType(HoverLikeButton)).top - likeBefore.top,
        moreOrLessEquals(bubbleShift, epsilon: 1),
      );
    });

    testWidgets(
      'Tin bị khung soạn tin che dở → nút hover không lộ ra đè lên khung soạn',
      (tester) async {
        // given — list cao 300px, khung soạn tin ngay bên dưới; tin nhiều dòng
        // chỉ lộ ~40px đầu, đáy thẻ (chỗ neo hàng nút + 👍) nằm dưới khung soạn.
        const listHeight = 300.0;
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Scaffold(
              body: Column(
                children: [
                  SizedBox(
                    height: listHeight,
                    child: ListView(
                      children: [
                        const SizedBox(height: listHeight - 40),
                        MessageBubble(
                          text: 'dòng đầu\ndòng hai\ndòng ba\ndòng bốn\nnăm',
                          timestamp: DateTime(2026, 7, 29, 22, 29),
                          isMe: false,
                          isClusterHead: true,
                          isClusterTail: true,
                          isLastFromMe: false,
                          onReply: () {},
                          onForward: () {},
                          onReactionSelect: (_) {},
                        ),
                      ],
                    ),
                  ),
                  const Expanded(
                    child: ColoredBox(
                      key: Key('composer'),
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

        // when
        // Rê vào phần tin còn lộ ra — tâm đoạn text đã nằm dưới khung soạn.
        final text = tester.getRect(find.textContaining('dòng'));
        await mouseAt(tester, Offset(text.left + 10, listHeight - 10));
        await settleHover(tester);

        // then — nút vẫn được dựng (tin đang hover) nhưng nằm ngoài khung nhìn
        // nên bị cắt: chạm vào chỗ đó phải trúng khung soạn, không trúng nút.
        final row = tester.getRect(find.byType(HoverActionRow));
        expect(
          row.top,
          greaterThan(listHeight),
          reason: 'kịch bản phải đặt hàng nút dưới mép danh sách',
        );
        final rowBox = tester.renderObject(find.byType(HoverActionRow));
        final hit = tester.hitTestOnBinding(row.center);
        expect(
          hit.path.any((entry) => entry.target == rowBox),
          isFalse,
          reason: 'phần nút tràn khỏi danh sách phải bị cắt cả vùng bắt chuột',
        );
      },
    );
  });

  group('Vùng kích hoạt hover', () {
    testWidgets('Hover khoảng trống cùng hàng → vẫn hiện hàng 3 nút', (
      tester,
    ) async {
      // Kiểu Zalo: rê chuột tới ngang tầm một tin là đủ, không phải nhắm trúng
      // thẻ. Trước đây vùng hover chỉ bọc bubble nên tin ngắn gần như không thể
      // với tới nếu con trỏ lệch ra khoảng trống bên cạnh.
      await tester.pumpWidget(wrap(buildBubble()));

      final row = tester.getRect(find.byType(MessageBubble));
      final bubble = tester.getRect(find.text('chào'));
      final emptySpotInRow = Offset(row.right - 20, row.center.dy);

      expect(
        emptySpotInRow.dx - bubble.right,
        greaterThan(100),
        reason: 'điểm hover phải nằm ngoài thẻ mới kiểm được hành vi mới',
      );

      await mouseAt(tester, emptySpotInRow);
      await settleHover(tester);

      expect(find.byType(HoverActionRow), findsOneWidget);
    });

    testWidgets('Rời hẳn khỏi hàng → hàng 3 nút ẩn đi', (tester) async {
      await tester.pumpWidget(wrap(buildBubble()));

      final row = tester.getRect(find.byType(MessageBubble));
      final gesture = await mouseAt(
        tester,
        Offset(row.right - 20, row.center.dy),
      );
      await settleHover(tester);
      expect(find.byType(HoverActionRow), findsOneWidget);

      await gesture.moveTo(Offset(row.center.dx, row.top - 40));
      await tester.pump(const Duration(milliseconds: 300)); // qua _hideDelay
      await tester.pumpAndSettle();

      expect(find.byType(HoverActionRow), findsNothing);
    });
  });

  group('Hover toolbar và picker không chồng nhau', () {
    testWidgets('Hover bubble → hiện hàng 3 nút, chưa có picker', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(buildBubble()));

      await mouseAt(tester, tester.getCenter(find.text('chào')));
      await settleHover(tester);

      expect(find.byType(HoverActionRow), findsOneWidget);
      expect(find.byType(ReactionPicker), findsNothing);
    });

    testWidgets('Rê từ bubble sang nút 👍 → picker mở, hàng 3 nút ẩn đi', (
      tester,
    ) async {
      // REGRESSION — picker rộng ~232px neo trên nút 👍 ở mép dưới bubble, phủ
      // đúng dải giữa thẻ nơi hàng 3 nút đứng → hai cụm icon lồng vào nhau.
      await tester.pumpWidget(wrap(buildBubble()));

      final gesture = await mouseAt(
        tester,
        tester.getCenter(find.text('chào')),
      );
      await settleHover(tester);
      expect(find.byType(HoverActionRow), findsOneWidget);

      await gesture.moveTo(tester.getCenter(find.byType(HoverLikeButton)));
      await settleHover(tester);

      expect(find.byType(ReactionPicker), findsOneWidget);
      expect(
        find.byType(HoverActionRow),
        findsNothing,
        reason: 'hàng 3 nút phải nhường chỗ khi picker đang mở',
      );
    });

    testWidgets('Rời picker về lại bubble → hàng 3 nút hiện lại', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(buildBubble()));

      final gesture = await mouseAt(
        tester,
        tester.getCenter(find.text('chào')),
      );
      await settleHover(tester);
      await gesture.moveTo(tester.getCenter(find.byType(HoverLikeButton)));
      await settleHover(tester);
      expect(find.byType(HoverActionRow), findsNothing);

      // Picker căn giữa trên nút 👍 nên với thẻ hẹp nó phủ luôn dòng chữ — phải
      // lùi xuống dải nằm DƯỚI picker mới tính là đã rời picker.
      final picker = tester.getRect(find.byType(ReactionPicker));
      final row = tester.getRect(find.byType(MessageBubble));
      await gesture.moveTo(
        Offset(row.right - 20, (picker.bottom + row.bottom) / 2),
      );
      await settleHover(tester);

      expect(find.byType(ReactionPicker), findsNothing);
      expect(find.byType(HoverActionRow), findsOneWidget);
    });

    testWidgets('Picker căn giữa ngay trên nút 👍, không dính một mép', (
      tester,
    ) async {
      // Kiểu Zalo: chỗ mặc định của picker là chính giữa phía trên nút 👍;
      // trước đây nó dính mép trái/phải tuỳ tin của ai nên lệch hẳn sang bên.
      await tester.pumpWidget(wrap(buildBubble()));

      final gesture = await mouseAt(
        tester,
        tester.getCenter(find.text('chào')),
      );
      await settleHover(tester);
      await gesture.moveTo(tester.getCenter(find.byType(HoverLikeButton)));
      await settleHover(tester);

      final like = tester.getRect(find.byType(HoverLikeButton));
      final picker = tester.getRect(find.byType(ReactionPicker));

      expect(
        (picker.center.dx - like.center.dx).abs(),
        // Bong bóng gọn (đệm 12px) đẩy nút 👍 sát mép hơn nên picker có thể
        // bị kẹp vào lề vài px.
        lessThan(12),
        reason: 'tâm picker phải trùng tâm nút 👍 khi màn còn đủ chỗ',
      );
      expect(
        picker.bottom,
        lessThanOrEqualTo(like.top),
        reason: 'picker nằm phía trên nút, không đè lên nút',
      );
    });

    testWidgets(
      'Cảm xúc tới trong lúc thanh hover đang mở → không trùng GlobalKey',
      (tester) async {
        // REGRESSION — nút 👍 đổi nhà khi tin có cảm xúc: từ lớp phủ thanh
        // hover sang cụm reaction trong bubble. Trước đây hai chỗ dùng CHUNG
        // một GlobalKey, nên chỉ cần cả hai cùng sống một nhịp (người khác thả
        // cảm xúc trong lúc mình đang rê chuột) là Flutter báo "Duplicate
        // GlobalKey", bỏ lại một MouseRegion không con trong lớp phủ → ô đỏ
        // giữa khung chat.
        late StateSetter setOuter;
        List<String> emojis = const [];
        await tester.pumpWidget(
          wrap(
            StatefulBuilder(
              builder: (context, setState) {
                setOuter = setState;
                return buildBubble(
                  reactionEmojis: emojis,
                  reactionCount: emojis.length,
                );
              },
            ),
          ),
        );

        await mouseAt(tester, tester.getCenter(find.text('chào')));
        await settleHover(tester);
        expect(find.byType(HoverLikeButton), findsOneWidget);

        setOuter(() => emojis = ['👍']);
        await settleHover(tester);

        expect(tester.takeException(), isNull);
        expect(
          find.byType(HoverLikeButton),
          findsNothing,
          reason: 'nút 👍 của lớp phủ phải nhường chỗ cho cụm reaction',
        );
        expect(find.byType(ReactionQuickLikeButton), findsOneWidget);
      },
    );

    testWidgets(
      'Tin đã có reaction → hover nút 👍 trong cụm cũng ẩn hàng 3 nút',
      (tester) async {
        // Case trong ảnh người dùng gửi: tin đã có 👍 nên nút thả nhanh nằm
        // trong cụm reaction (không thuộc toolbar overlay) — picker vẫn phải
        // đẩy hàng 3 nút đi.
        await tester.pumpWidget(
          wrap(
            buildBubble(
              reactionEmojis: const ['👍'],
              reactionCount: 1,
              mySelectedEmoji: '👍',
            ),
          ),
        );

        final gesture = await mouseAt(
          tester,
          tester.getCenter(find.text('chào')),
        );
        await settleHover(tester);
        expect(find.byType(HoverActionRow), findsOneWidget);

        await gesture.moveTo(
          tester.getCenter(find.byType(ReactionQuickLikeButton)),
        );
        await settleHover(tester);

        expect(find.byType(ReactionPicker), findsOneWidget);
        expect(find.byType(HoverActionRow), findsNothing);
      },
    );
  });
}
