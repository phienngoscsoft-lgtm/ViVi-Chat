import 'package:chat_frontend/data/models/call_interaction.dart';
import 'package:chat_frontend/features/call/widgets/qa_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 022 — Sheet Hỏi–Đáp: gửi câu hỏi, badge đã trả lời, upvote toggle
/// (T030/T036).
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: child),
  );

  QuestionView question({
    String id = 'cq_1',
    bool answered = false,
    int upvoteCount = 0,
    bool upvotedByMe = false,
  }) => QuestionView(
    id: id,
    text: 'Slide 3 lấy số liệu ở đâu?',
    askerId: 'u_bob',
    answered: answered,
    upvoteCount: upvoteCount,
    upvotedByMe: upvotedByMe,
    createdAt: 1700000000000,
  );

  group('Gửi câu hỏi', () {
    testWidgets('nhập text rồi bấm gửi → onAsk(text), ô nhập được xoá', (
      tester,
    ) async {
      String? asked;
      await tester.pumpWidget(
        wrap(
          QaSheetView(
            questions: const [],
            isHost: false,
            myId: 'u_me',
            onAsk: (text) async => asked = text,
            onUpvote: (_, _) async {},
            onAnswer: (_, _) async {},
          ),
        ),
      );

      await tester.enterText(find.byKey(const Key('qa-input')), 'Câu hỏi mới?');
      await tester.tap(find.byKey(const Key('qa-send')));
      await tester.pump();

      expect(asked, 'Câu hỏi mới?');
      final field = tester.widget<TextField>(find.byKey(const Key('qa-input')));
      expect(field.controller?.text, isEmpty);
    });

    testWidgets('text rỗng → không gọi onAsk', (tester) async {
      var called = false;
      await tester.pumpWidget(
        wrap(
          QaSheetView(
            questions: const [],
            isHost: false,
            myId: 'u_me',
            onAsk: (_) async => called = true,
            onUpvote: (_, _) async {},
            onAnswer: (_, _) async {},
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('qa-send')));
      await tester.pump();
      expect(called, isFalse);
    });
  });

  group('Trạng thái đã trả lời', () {
    testWidgets('answered=true → hiện badge Đã trả lời', (tester) async {
      await tester.pumpWidget(
        wrap(
          QaSheetView(
            questions: [question(answered: true)],
            isHost: false,
            myId: 'u_me',
            onAsk: (_) async {},
            onUpvote: (_, _) async {},
            onAnswer: (_, _) async {},
          ),
        ),
      );

      expect(find.byKey(const Key('qa-answered-badge')), findsOneWidget);
    });

    testWidgets('nút đánh dấu đã trả lời CHỈ host thấy', (tester) async {
      // participant: không có nút answer.
      await tester.pumpWidget(
        wrap(
          QaSheetView(
            questions: [question()],
            isHost: false,
            myId: 'u_me',
            onAsk: (_) async {},
            onUpvote: (_, _) async {},
            onAnswer: (_, _) async {},
          ),
        ),
      );
      expect(find.byKey(const Key('qa-answer-cq_1')), findsNothing);

      // host: có nút, bấm → onAnswer(id, true).
      String? answeredId;
      bool? answeredValue;
      await tester.pumpWidget(
        wrap(
          QaSheetView(
            questions: [question()],
            isHost: true,
            myId: 'u_me',
            onAsk: (_) async {},
            onUpvote: (_, _) async {},
            onAnswer: (id, answered) async {
              answeredId = id;
              answeredValue = answered;
            },
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('qa-answer-cq_1')));
      await tester.pump();
      expect(answeredId, 'cq_1');
      expect(answeredValue, isTrue);
    });
  });

  group('Upvote idempotent (hiển thị theo upvotedByMe)', () {
    testWidgets('chưa upvote → bấm gửi up=true, hiện số đếm', (tester) async {
      bool? up;
      await tester.pumpWidget(
        wrap(
          QaSheetView(
            questions: [question(upvoteCount: 2, upvotedByMe: false)],
            isHost: false,
            myId: 'u_me',
            onAsk: (_) async {},
            onUpvote: (_, value) async => up = value,
            onAnswer: (_, _) async {},
          ),
        ),
      );

      expect(find.byKey(const Key('qa-upvote-count-cq_1')), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.byKey(const Key('qa-upvote-cq_1')));
      await tester.pump();
      expect(up, isTrue);
    });

    testWidgets('đã upvote → bấm lần nữa gửi up=false (rút lại)', (
      tester,
    ) async {
      bool? up;
      await tester.pumpWidget(
        wrap(
          QaSheetView(
            questions: [question(upvoteCount: 3, upvotedByMe: true)],
            isHost: false,
            myId: 'u_me',
            onAsk: (_) async {},
            onUpvote: (_, value) async => up = value,
            onAnswer: (_, _) async {},
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('qa-upvote-cq_1')));
      await tester.pump();
      expect(up, isFalse);
    });
  });
}
