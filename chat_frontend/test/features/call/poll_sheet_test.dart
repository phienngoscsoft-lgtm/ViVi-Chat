import 'package:chat_frontend/data/models/call_interaction.dart';
import 'package:chat_frontend/features/call/widgets/poll_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 022 — Sheet bình chọn: bỏ phiếu + KHOÁ sau khi đã gửi (R3, T023/T024).
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );

  PollView openPoll({String type = 'single', List<String>? myVote}) => PollView(
    id: 'cpoll_1',
    question: 'Khung giờ họp?',
    type: type,
    closed: false,
    options: const [
      OptionResult(optionId: 'o1', text: '9h', voteCount: 2),
      OptionResult(optionId: 'o2', text: '14h', voteCount: 1),
    ],
    myVote: myVote,
  );

  group('Bỏ phiếu', () {
    testWidgets(
      'single-choice: chọn 1 phương án rồi gửi → onSubmitVote([o1])',
      (tester) async {
        List<String>? submitted;
        await tester.pumpWidget(
          wrap(
            PollSheetView(
              poll: openPoll(),
              isHost: false,
              onSubmitVote: (ids) async => submitted = ids,
              onClose: () async {},
            ),
          ),
        );

        // Nút gửi bị vô hiệu khi chưa chọn.
        final submitBtn = tester.widget<FilledButton>(
          find.byKey(const Key('poll-submit-vote')),
        );
        expect(submitBtn.onPressed, isNull);

        await tester.tap(find.byKey(const Key('poll-option-o1')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('poll-submit-vote')));
        await tester.pump();

        expect(submitted, ['o1']);
      },
    );

    testWidgets('single-choice: chọn phương án khác thay thế lựa chọn cũ', (
      tester,
    ) async {
      List<String>? submitted;
      await tester.pumpWidget(
        wrap(
          PollSheetView(
            poll: openPoll(),
            isHost: false,
            onSubmitVote: (ids) async => submitted = ids,
            onClose: () async {},
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('poll-option-o1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('poll-option-o2')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('poll-submit-vote')));
      await tester.pump();

      expect(submitted, ['o2']);
    });

    testWidgets('multiple-choice: chọn 2 phương án → gửi cả hai', (
      tester,
    ) async {
      List<String>? submitted;
      await tester.pumpWidget(
        wrap(
          PollSheetView(
            poll: openPoll(type: 'multiple'),
            isHost: false,
            onSubmitVote: (ids) async => submitted = ids,
            onClose: () async {},
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('poll-option-o1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('poll-option-o2')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('poll-submit-vote')));
      await tester.pump();

      expect(submitted, containsAll(['o1', 'o2']));
    });
  });

  group('Khoá sau khi đã bỏ phiếu (R3)', () {
    testWidgets('myVote != null → ẩn nút gửi, hiện kết quả + ghi chú đã chốt', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          PollSheetView(
            poll: openPoll(myVote: const ['o1']),
            isHost: false,
            onSubmitVote: (_) async {},
            onClose: () async {},
          ),
        ),
      );

      expect(find.byKey(const Key('poll-submit-vote')), findsNothing);
      expect(find.byKey(const Key('poll-voted-note')), findsOneWidget);
      // Chuyển sang chế độ kết quả (thanh tỷ lệ theo optionId).
      expect(find.byKey(const Key('poll-result-o1')), findsOneWidget);
      expect(find.byKey(const Key('poll-result-o2')), findsOneWidget);
    });
  });

  group('Đóng bình chọn', () {
    testWidgets('closed=true → hiện badge Đã đóng, không có nút gửi', (
      tester,
    ) async {
      final closedPoll = PollView(
        id: 'cpoll_1',
        question: 'Q',
        type: 'single',
        closed: true,
        options: const [OptionResult(optionId: 'o1', text: '9h', voteCount: 3)],
      );
      await tester.pumpWidget(
        wrap(
          PollSheetView(
            poll: closedPoll,
            isHost: true,
            onSubmitVote: (_) async {},
            onClose: () async {},
          ),
        ),
      );

      expect(find.byKey(const Key('poll-closed-badge')), findsOneWidget);
      expect(find.byKey(const Key('poll-submit-vote')), findsNothing);
      // Poll đã đóng thì host cũng không còn nút đóng.
      expect(find.byKey(const Key('poll-close')), findsNothing);
    });

    testWidgets('host + poll mở → có nút đóng, gọi onClose', (tester) async {
      var closed = false;
      await tester.pumpWidget(
        wrap(
          PollSheetView(
            poll: openPoll(),
            isHost: true,
            onSubmitVote: (_) async {},
            onClose: () async => closed = true,
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('poll-close')));
      await tester.pump();
      expect(closed, isTrue);
    });
  });
}
