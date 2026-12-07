import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Widget test cho US1 — Reply quote rendering trong MessageBubble.
///
/// Mỗi case bao một MessageBubble trong MaterialApp tối thiểu. Verify hành vi
/// thuần presentational: quote panel có/không, placeholder khi tin gốc đã thu
/// hồi, callback onTapQuote fired đúng parentMessageId.
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  testWidgets(
    'Bubble có replyTo non-null → render quote panel với senderName + snippet',
    (tester) async {
      await tester.pumpWidget(
        wrap(
          MessageBubble(
            text: 'đồng ý',
            timestamp: DateTime(2026, 5, 17, 10, 30),
            isMe: true,
            isClusterHead: true,
            isClusterTail: true,
            isLastFromMe: true,
            replyTo: const ReplyToRef(
              messageId: 'm_parent',
              snippet: 'tin một của Alice',
              senderName: 'Alice',
              isRecalled: false,
            ),
          ),
        ),
      );

      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('tin một của Alice'), findsOneWidget);
      expect(find.text('đồng ý'), findsOneWidget);
    },
  );

  testWidgets(
    'Bubble có replyTo.isRecalled=true → quote panel hiển thị "Tin nhắn đã thu hồi"',
    (tester) async {
      await tester.pumpWidget(
        wrap(
          MessageBubble(
            text: 'phản hồi',
            timestamp: DateTime(2026, 5, 17, 10, 30),
            isMe: false,
            isClusterHead: true,
            isClusterTail: true,
            isLastFromMe: false,
            replyTo: const ReplyToRef(
              messageId: 'm_parent',
              snippet: null, // server đã wipe khi parent recall
              senderName: 'Alice',
              isRecalled: true,
            ),
          ),
        ),
      );

      // Quote panel placeholder
      expect(find.text('Tin nhắn đã thu hồi'), findsOneWidget);
      // Body bubble vẫn render text bình thường
      expect(find.text('phản hồi'), findsOneWidget);
    },
  );

  testWidgets(
    'Bubble có isRecalled=true → placeholder "Tin nhắn đã thu hồi" thay text, KHÔNG render quote panel',
    (tester) async {
      await tester.pumpWidget(
        wrap(
          MessageBubble(
            text: 'nội dung gốc (đáng lẽ không render)',
            timestamp: DateTime(2026, 5, 17, 10, 30),
            isMe: true,
            isClusterHead: true,
            isClusterTail: true,
            isLastFromMe: true,
            isRecalled: true,
            // Dù replyTo được truyền, recall override → quote panel KHÔNG hiện.
            replyTo: const ReplyToRef(
              messageId: 'm_parent',
              snippet: 'snippet vẫn còn',
              senderName: 'Alice',
              isRecalled: false,
            ),
          ),
        ),
      );

      expect(find.text('Tin nhắn đã thu hồi'), findsOneWidget);
      // Text gốc bị che hoàn toàn
      expect(find.text('nội dung gốc (đáng lẽ không render)'), findsNothing);
      // Quote panel KHÔNG hiện (snippet không tìm được)
      expect(find.text('snippet vẫn còn'), findsNothing);
      expect(find.text('Alice'), findsNothing);
    },
  );

  testWidgets(
    'Tap vào quote panel → callback onTapQuote fired với parentMessageId',
    (tester) async {
      String? tappedParentId;
      await tester.pumpWidget(
        wrap(
          MessageBubble(
            text: 'reply',
            timestamp: DateTime(2026, 5, 17, 10, 30),
            isMe: false,
            isClusterHead: true,
            isClusterTail: true,
            isLastFromMe: false,
            replyTo: const ReplyToRef(
              messageId: 'm_parent_xyz',
              snippet: 'tin gốc',
              senderName: 'Alice',
              isRecalled: false,
            ),
            onTapQuote: (parentId) => tappedParentId = parentId,
          ),
        ),
      );

      await tester.tap(find.text('tin gốc'));
      await tester.pump();

      expect(tappedParentId, 'm_parent_xyz');
    },
  );

  /// Kiểu Zalo: khung trích dẫn rộng đúng bằng nội dung tin nhắn — trích dẫn
  /// dài không được tự kéo bubble giãn ra, trích dẫn ngắn không được để hở.
  group('Bề rộng khung trích dẫn', () {
    const longSnippet =
        'tin gốc rất dài, dài hơn hẳn câu trả lời bên dưới nên nếu để tự do '
        'thì nó sẽ kéo cả bubble giãn ra theo chiều dài của chính nó';

    Widget bubbleReplying(String replyText) => wrap(
      MessageBubble(
        text: replyText,
        timestamp: DateTime(2026, 5, 17, 10, 30),
        isMe: true,
        isClusterHead: true,
        isClusterTail: false,
        isLastFromMe: true,
        replyTo: const ReplyToRef(
          messageId: 'm_parent',
          snippet: longSnippet,
          senderName: 'Alice',
          isRecalled: false,
        ),
      ),
    );

    double quoteWidth(WidgetTester tester) => tester
        .getSize(
          find
              .ancestor(
                of: find.text(longSnippet),
                matching: find.byType(InkWell),
              )
              .first,
        )
        .width;

    testWidgets(
      'Trích dẫn dài hơn câu trả lời → khung trích dẫn co về đúng bề rộng nội dung',
      (tester) async {
        // given — câu trả lời đủ dài để vượt sàn tối thiểu của trích dẫn
        const replyText =
            'câu trả lời có độ dài trung bình để làm mốc đo bề rộng';
        await tester.pumpWidget(bubbleReplying(replyText));

        // then — trích dẫn bám đúng bề rộng dòng text trả lời, không kéo rộng thêm
        final bodyWidth = tester.getSize(find.text(replyText)).width;
        expect(bodyWidth, greaterThan(160));
        expect(quoteWidth(tester), bodyWidth);
      },
    );

    testWidgets(
      'Trả lời cực ngắn → khung trích dẫn không hẹp hơn sàn tối thiểu 160',
      (tester) async {
        await tester.pumpWidget(bubbleReplying('ok'));

        expect(quoteWidth(tester), 160);
      },
    );
  });
}
