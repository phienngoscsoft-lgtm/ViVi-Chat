import 'package:chat_frontend/data/models/poll.dart';
import 'package:chat_frontend/features/chat/widgets/poll_card.dart';
import 'package:chat_frontend/features/chat/widgets/poll_detail_sheet.dart';
import 'package:chat_frontend/features/chat/widgets/poll_dialog_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 026 — thẻ bình chọn giữa khung chat và hộp thoại hai trang.
///
/// Bất biến quan trọng nhất: **thẻ không bỏ phiếu được**. Mọi thay đổi phiếu
/// phải đi qua hộp thoại và nút xác nhận, nên không có đường nào chạm nhầm mà
/// đổi phiếu của chính mình.
void main() {
  Poll pollWith(
    Map<String, List<String>> optionsByVoters, {
    bool allowMultiple = false,
    bool closed = false,
  }) {
    final options = <PollOption>[];
    var index = 0;
    for (final entry in optionsByVoters.entries) {
      options.add(
        PollOption(
          id: 'opt$index',
          text: entry.key,
          voteCount: entry.value.length,
          voterIds: entry.value,
        ),
      );
      index++;
    }
    final distinct = <String>{
      for (final voters in optionsByVoters.values) ...voters,
    };
    return Poll(
      id: 'poll1',
      conversationId: 'conv1',
      creatorId: 'alice',
      question: 'Tối nay ăn gì ?',
      allowMultiple: allowMultiple,
      closed: closed,
      totalVoters: distinct.length,
      options: options,
    );
  }

  List<PollVoter> resolver(List<String> ids) => [
    for (final id in ids)
      PollVoter(userId: id, displayName: 'Tên $id', isMe: id == 'me'),
  ];

  group('PollCard — thẻ giữa khung chat', () {
    testWidgets(
      'Hiện câu hỏi, kiểu chọn, số người và số phiếu từng phương án',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Scaffold(
              body: PollCard(
                poll: pollWith({
                  'Cơm': ['me'],
                  'Cá': <String>[],
                }, allowMultiple: true),
                myUserId: 'me',
                onOpenVote: () {},
                onOpenDetail: () {},
              ),
            ),
          ),
        );

        expect(find.text('Tối nay ăn gì ?'), findsOneWidget);
        expect(find.text('Chọn nhiều phương án'), findsOneWidget);
        expect(find.text('1 người đã bình chọn'), findsOneWidget);
        expect(find.text('Cơm'), findsOneWidget);
        expect(find.text('1'), findsOneWidget);
        expect(find.text('0'), findsOneWidget);
      },
    );

    testWidgets('Chạm thẻ mở hộp thoại bỏ phiếu, không đổi phiếu', (
      tester,
    ) async {
      var voteOpened = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: PollCard(
              poll: pollWith({
                'Cơm': ['u1'],
              }),
              myUserId: 'me',
              onOpenVote: () => voteOpened++,
              onOpenDetail: () {},
            ),
          ),
        ),
      );

      await tester.tap(find.text('Cơm'));
      await tester.pumpAndSettle();

      expect(voteOpened, 1);
    });

    testWidgets('Chạm liên kết số người mở màn chi tiết', (tester) async {
      var detailOpened = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: PollCard(
              poll: pollWith({
                'Cơm': ['u1'],
              }),
              myUserId: 'me',
              onOpenVote: () {},
              onOpenDetail: () => detailOpened++,
            ),
          ),
        ),
      );

      await tester.tap(find.text('1 người đã bình chọn'));
      await tester.pumpAndSettle();

      expect(detailOpened, 1);
    });

    testWidgets('Nhãn nút đổi theo trạng thái phiếu của mình', (tester) async {
      Future<void> pump(Poll poll) => tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: PollCard(
              poll: poll,
              myUserId: 'me',
              onOpenVote: () {},
              onOpenDetail: () {},
            ),
          ),
        ),
      );

      await pump(
        pollWith({
          'Cơm': ['u1'],
        }),
      );
      expect(find.text('Bình chọn'), findsOneWidget);

      await pump(
        pollWith({
          'Cơm': ['me'],
        }),
      );
      expect(find.text('Đổi lựa chọn'), findsOneWidget);

      await pump(
        pollWith({
          'Cơm': ['me'],
        }, closed: true),
      );
      expect(find.text('Đã kết thúc'), findsOneWidget);
    });

    testWidgets('Chưa ai bỏ phiếu → liên kết vẫn mở được màn chi tiết', (
      tester,
    ) async {
      var detailOpened = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: PollCard(
              poll: pollWith({'Cơm': <String>[]}),
              myUserId: 'me',
              onOpenVote: () {},
              onOpenDetail: () => detailOpened++,
            ),
          ),
        ),
      );

      await tester.tap(find.text('Chưa có ai bình chọn'));
      await tester.pumpAndSettle();

      expect(detailOpened, 1);
    });
  });

  group('PollCard — thẻ chia sẻ (bình chọn được chuyển tiếp)', () {
    Widget sharedCard({
      VoidCallback? onOpenSource,
      VoidCallback? onOpenVote,
      VoidCallback? onOpenDetail,
    }) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: PollCard(
          // Server ẩn voterIds trên tin đã chuyển tiếp, chỉ còn số phiếu.
          poll: Poll(
            id: 'poll1',
            conversationId: 'conv-goc',
            creatorId: 'alice',
            question: 'Tối nay ăn gì ?',
            allowMultiple: false,
            closed: false,
            totalVoters: 2,
            options: const [
              PollOption(id: 'opt0', text: 'Cơm', voteCount: 2, voterIds: []),
            ],
          ),
          myUserId: 'me',
          isShared: true,
          onOpenSource: onOpenSource,
          onOpenVote: onOpenVote ?? () {},
          onOpenDetail: onOpenDetail ?? () {},
        ),
      ),
    );

    testWidgets(
      'Hiện nhãn chia sẻ + nút "Xem bình chọn", không có nút bỏ phiếu',
      (tester) async {
        await tester.pumpWidget(sharedCard(onOpenSource: () {}));

        expect(find.text(PollCard.sharedLabel), findsOneWidget);
        expect(find.text(PollCard.openSourceLabel), findsOneWidget);
        expect(find.text('Bình chọn'), findsNothing);
        expect(find.text('2 người đã bình chọn'), findsOneWidget);
      },
    );

    testWidgets('Chạm thẻ KHÔNG mở hộp thoại bỏ phiếu', (tester) async {
      var voteOpened = 0;
      await tester.pumpWidget(
        sharedCard(onOpenSource: () {}, onOpenVote: () => voteOpened++),
      );

      await tester.tap(find.text('Cơm'));
      await tester.pumpAndSettle();

      expect(voteOpened, 0);
    });

    testWidgets(
      'Chạm dòng số người KHÔNG mở màn chi tiết (không còn danh sách)',
      (tester) async {
        var detailOpened = 0;
        await tester.pumpWidget(
          sharedCard(onOpenSource: () {}, onOpenDetail: () => detailOpened++),
        );

        await tester.tap(find.text('2 người đã bình chọn'));
        await tester.pumpAndSettle();

        expect(detailOpened, 0);
      },
    );

    testWidgets('Nút "Xem bình chọn" gọi onOpenSource', (tester) async {
      var opened = 0;
      await tester.pumpWidget(sharedCard(onOpenSource: () => opened++));

      await tester.tap(find.text(PollCard.openSourceLabel));
      await tester.pumpAndSettle();

      expect(opened, 1);
    });
  });

  group('showPollDialog — kích thước khung trên màn rộng', () {
    /// Mở hộp thoại thật (không dựng `PollDialogView` trần) để đo khung.
    Future<void> openDialog(WidgetTester tester, Poll poll) async {
      // Màn rộng (≥ 900px) để `showPollDialog` chọn nhánh hộp thoại thay vì
      // bảng trượt từ đáy.
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPollDialog(
                  context,
                  poll: ValueNotifier<Poll?>(poll),
                  myUserId: 'me',
                  creatorLabel: 'Tạo bởi Alice · Hôm nay',
                  resolveVoters: resolver,
                  onSubmitVote: (_) async {},
                  initialPage: PollDialogPage.detail,
                ),
                child: const Text('mở'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
    }

    testWidgets('Khung rộng hơn hẳn bề ngang thẻ bình chọn trong khung chat', (
      tester,
    ) async {
      await openDialog(
        tester,
        pollWith({
          'Cơm': ['u1'],
          'Cá': ['me'],
        }),
      );

      // Đo nội dung khung, không đo `Dialog` (widget này phủ kín màn để căn giữa).
      final width = tester.getSize(find.byType(PollDialogView)).width;
      expect(
        width,
        greaterThan(PollCard.maxCardWidth),
        reason: 'hộp thoại phải rộng hơn thẻ trong khung chat',
      );
      expect(width, lessThanOrEqualTo(520));
    });

    // Ít người bỏ phiếu mà khung vẫn cao kịch trần thì hộp thoại toàn khoảng
    // trống — đó là lý do danh sách chi tiết dùng shrinkWrap.
    testWidgets('Ít người bỏ phiếu → khung ôm nội dung, không cao kịch trần', (
      tester,
    ) async {
      await openDialog(
        tester,
        pollWith({
          'Cơm': ['u1'],
        }),
      );

      expect(tester.getSize(find.byType(PollDialogView)).height, lessThan(720));
    });
  });

  group('PollDialogView — hộp thoại hai trang', () {
    Widget host(
      Poll poll, {
      PollDialogPage page = PollDialogPage.vote,
      Future<void> Function(List<String>)? onSubmit,
    }) {
      return MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: PollDialogView(
            poll: ValueNotifier<Poll?>(poll),
            myUserId: 'me',
            creatorLabel: 'Tạo bởi Alice · Hôm nay',
            resolveVoters: resolver,
            onSubmitVote: onSubmit ?? (_) async {},
            initialPage: page,
          ),
        ),
      );
    }

    testWidgets('Trang bỏ phiếu: tiêu đề, người tạo, hàng chân đầy đủ', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          pollWith({
            'Cơm': ['u1'],
          }),
        ),
      );

      expect(find.text('Bình chọn'), findsOneWidget);
      expect(find.text('Tạo bởi Alice · Hôm nay'), findsOneWidget);
      expect(find.text('Huỷ'), findsOneWidget);
      expect(find.text('Xác nhận'), findsOneWidget);
      expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
    });

    // FR-040 — chưa đổi gì thì không xác nhận được.
    testWidgets('Nút xác nhận chỉ bật sau khi đổi lựa chọn', (tester) async {
      final submitted = <List<String>>[];
      await tester.pumpWidget(
        host(
          pollWith({
            'Cơm': ['u1'],
            'Cá': <String>[],
          }),
          onSubmit: (ids) async => submitted.add(ids),
        ),
      );

      final confirm = find.widgetWithText(TextButton, 'Xác nhận');
      expect(tester.widget<TextButton>(confirm).onPressed, isNull);

      await tester.tap(find.text('Cơm'));
      await tester.pumpAndSettle();

      expect(tester.widget<TextButton>(confirm).onPressed, isNotNull);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(submitted, [
        ['opt0'],
      ]);
    });

    // FR-032 — chi tiết là trang trong cùng khung, hàng chân giữ nguyên.
    testWidgets('Chuyển sang trang chi tiết vẫn giữ hàng chân, back quay lại', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          pollWith({
            'Cơm': ['u1'],
          }),
        ),
      );

      await tester.tap(find.text('1 người đã bình chọn'));
      await tester.pumpAndSettle();

      expect(find.text('Chi tiết bình chọn'), findsOneWidget);
      expect(find.text('Cơm (1)'), findsOneWidget);
      expect(find.text('Huỷ'), findsOneWidget);
      expect(find.text('Xác nhận'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back_ios_new));
      await tester.pumpAndSettle();

      expect(find.text('Bình chọn'), findsOneWidget);
    });

    testWidgets('Mở thẳng ở trang chi tiết vẫn back về trang bỏ phiếu', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          pollWith({
            'Cơm': ['u1'],
          }),
          page: PollDialogPage.detail,
        ),
      );

      expect(find.text('Chi tiết bình chọn'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back_ios_new));
      await tester.pumpAndSettle();
      expect(find.text('Bình chọn'), findsOneWidget);
    });

    testWidgets(
      'Xác nhận bình chọn chỉ đóng hộp thoại, không pop nhầm màn hình chat',
      (tester) async {
        final pollNotifier = ValueNotifier<Poll?>(
          pollWith({
            'Cơm': ['u1'],
            'Cá': <String>[],
          }),
        );

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            initialRoute: '/chat',
            routes: {
              '/chat': (context) => Scaffold(
                body: Builder(
                  builder: (ctx) => TextButton(
                    onPressed: () async {
                      await showPollDialog(
                        ctx,
                        poll: pollNotifier,
                        myUserId: 'me',
                        creatorLabel: 'Tạo bởi Alice',
                        resolveVoters: resolver,
                        onSubmitVote: (ids) async {
                          pollNotifier.value = pollWith({
                            'Cơm': ['u1'],
                            'Cá': ['me'],
                          });
                        },
                      );
                      pollNotifier.value = null;
                    },
                    child: const Text('Mở poll'),
                  ),
                ),
              ),
            },
          ),
        );

        await tester.tap(find.text('Mở poll'));
        await tester.pumpAndSettle();

        // Chọn phương án mới
        await tester.tap(find.text('Cá'));
        await tester.pumpAndSettle();

        // Bấm xác nhận
        await tester.tap(find.text('Xác nhận'));
        await tester.pumpAndSettle();

        // Màn hình chat gốc vẫn nguyên vẹn
        expect(find.text('Mở poll'), findsOneWidget);
      },
    );
  });

  group('estimatePollCardHeight — cuộn tới thẻ (lỗi banner ghim trỏ sai)', () {
    // Trước khi có hàm này, thẻ bình chọn rơi vào nhánh ước lượng chung của tin
    // không có text (~36px) trong khi thẻ thật cao vài trăm pixel → banner ghim
    // nhảy lệch hẳn khỏi thẻ.
    test('Cao hơn hẳn ước lượng của một bong bóng trống (~36px)', () {
      final height = estimatePollCardHeight(
        pollWith({'Cơm': <String>[], 'Cá': <String>[], 'Thịt': <String>[]}),
      );

      expect(height, greaterThan(180));
    });

    test('Càng nhiều phương án càng cao, mỗi phương án cộng đúng một khối', () {
      final two = estimatePollCardHeight(
        pollWith({'A': <String>[], 'B': <String>[]}),
      );
      final three = estimatePollCardHeight(
        pollWith({'A': <String>[], 'B': <String>[], 'C': <String>[]}),
      );

      expect(three - two, 39);
    });

    test('Thẻ chia sẻ cao hơn thẻ thường đúng phần nhãn "được chia sẻ"', () {
      final poll = pollWith({'A': <String>[]});

      expect(
        estimatePollCardHeight(poll, isShared: true) -
            estimatePollCardHeight(poll),
        20,
      );
    });

    test('Câu hỏi dài xuống dòng làm thẻ cao thêm', () {
      final short = estimatePollCardHeight(pollWith({'A': <String>[]}));
      final long = Poll(
        id: 'p',
        conversationId: 'c',
        creatorId: 'alice',
        question: 'Câu hỏi rất dài ' * 8,
        allowMultiple: false,
        closed: false,
        totalVoters: 0,
        options: const [
          PollOption(id: 'opt0', text: 'A', voteCount: 0, voterIds: []),
        ],
      );

      expect(estimatePollCardHeight(long), greaterThan(short));
    });
  });

  group('PollCard — nhảy tới thẻ', () {
    // Cùng cặp màu vàng/cam với bong bóng tin nhắn để người dùng nhận ra đây là
    // cùng một hiệu ứng "vừa nhảy tới đây".
    testWidgets('isHighlighted → nền vàng + viền cam', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: PollCard(
              poll: pollWith({'Cơm': <String>[]}),
              myUserId: 'me',
              isHighlighted: true,
              onOpenVote: () {},
              onOpenDetail: () {},
            ),
          ),
        ),
      );

      final decorated = tester
          .widgetList<Container>(find.byType(Container))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .toList();
      expect(
        decorated.any((d) => d.color == const Color(0xFFFFF3C4)),
        isTrue,
        reason: 'thẻ vừa nhảy tới phải có nền vàng nhạt',
      );
    });
  });
}
