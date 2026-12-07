import 'package:chat_frontend/data/models/poll.dart';
import 'package:chat_frontend/features/chat/widgets/poll_dialog_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 026 — nút bánh răng ở chân hộp thoại bình chọn: lối vào thứ hai tới
/// đúng bộ hành động quản lý của menu ngữ cảnh (ghim / chia sẻ / kết thúc).
void main() {
  const openPoll = Poll(
    id: 'p_1',
    conversationId: 'c_1',
    creatorId: 'u_me',
    question: 'Trưa nay ăn gì',
    allowMultiple: false,
    closed: false,
    totalVoters: 0,
    options: [
      PollOption(id: 'o_1', text: 'Cơm'),
      PollOption(id: 'o_2', text: 'Phở'),
    ],
  );

  const closedPoll = Poll(
    id: 'p_2',
    conversationId: 'c_1',
    creatorId: 'u_me',
    question: 'Bình chọn đã đóng',
    allowMultiple: false,
    closed: true,
    totalVoters: 0,
    options: [
      PollOption(id: 'o_1', text: 'Cơm'),
      PollOption(id: 'o_2', text: 'Phở'),
    ],
  );

  Future<void> pumpDialog(
    WidgetTester tester, {
    required PollDialogActions actions,
    Poll poll = openPoll,
  }) async {
    final notifier = ValueNotifier<Poll?>(poll);
    addTearDown(notifier.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: PollDialogView(
            poll: notifier,
            myUserId: 'u_me',
            creatorLabel: 'Tạo bởi Bạn',
            resolveVoters: (_) => const [],
            onSubmitVote: (_) async {},
            actions: actions,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openSettingsMenu(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
  }

  group('Nút bánh răng', () {
    testWidgets('Không có hành động nào → biểu tượng tĩnh, không bấm được', (
      tester,
    ) async {
      await pumpDialog(tester, actions: const PollDialogActions());

      expect(find.byType(IconButton), findsOneWidget); // chỉ còn nút Đóng
      expect(
        find.ancestor(
          of: find.byIcon(Icons.settings_outlined),
          matching: find.byType(IconButton),
        ),
        findsNothing,
      );
    });

    testWidgets('Có hành động → bấm mở menu Ghim / Chia sẻ / Kết thúc', (
      tester,
    ) async {
      await pumpDialog(
        tester,
        actions: PollDialogActions(
          isPinned: () => false,
          onTogglePin: () async {},
          onShareToGroup: () async {},
          onClosePoll: () async {},
        ),
      );

      await openSettingsMenu(tester);

      expect(find.text('Ghim bình chọn'), findsOneWidget);
      expect(find.text('Chia sẻ vào nhóm'), findsOneWidget);
      expect(find.text('Kết thúc bình chọn'), findsOneWidget);
    });

    testWidgets('Đang ghim → chọn "Bỏ ghim bình chọn" gọi đúng callback', (
      tester,
    ) async {
      // given
      var unpinned = false;
      await pumpDialog(
        tester,
        actions: PollDialogActions(
          isPinned: () => true,
          onTogglePin: () async => unpinned = true,
        ),
      );

      // when
      await openSettingsMenu(tester);
      await tester.tap(find.text('Bỏ ghim bình chọn'));
      await tester.pumpAndSettle();

      // then
      expect(unpinned, isTrue);
    });

    testWidgets('Bình chọn đã đóng → menu không còn mục kết thúc', (
      tester,
    ) async {
      await pumpDialog(
        tester,
        poll: closedPoll,
        actions: PollDialogActions(
          isPinned: () => false,
          onTogglePin: () async {},
          onClosePoll: () async {},
        ),
      );

      await openSettingsMenu(tester);

      expect(find.text('Kết thúc bình chọn'), findsNothing);
      expect(find.text('Ghim bình chọn'), findsOneWidget);
    });

    testWidgets('Không có quyền kết thúc → menu chỉ còn mục ghim', (
      tester,
    ) async {
      await pumpDialog(
        tester,
        actions: PollDialogActions(
          isPinned: () => false,
          onTogglePin: () async {},
        ),
      );

      await openSettingsMenu(tester);

      expect(find.text('Ghim bình chọn'), findsOneWidget);
      expect(find.text('Chia sẻ vào nhóm'), findsNothing);
      expect(find.text('Kết thúc bình chọn'), findsNothing);
    });
  });
}
