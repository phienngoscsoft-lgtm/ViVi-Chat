import 'package:chat_frontend/features/chat/search/chat_search_pane.dart';
import 'package:chat_frontend/features/chat/search/widgets/sender_filter_chip.dart';
import 'package:chat_frontend/features/chat/state/sender_profiles_state.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _myUserId = 'me';

/// Ô tìm tên trong popup — phân biệt với ô soạn tin giả lập của [_chipApp].
final _popupSearchBox = find.widgetWithText(TextField, 'Tìm kiếm');

bool _hasFocus(WidgetTester tester, Finder textField) =>
    tester.widget<TextField>(textField).focusNode!.hasFocus;

/// Nhóm 18 người — đông hơn hẳn 5 người
/// của `topMembers` nên lộ ra nếu bộ lọc lấy nhầm nguồn.
Map<String, SenderProfile> _roomOf18Members() => {
  _myUserId: const SenderProfile(displayName: 'Ngô Văn Phiên'),
  for (var i = 1; i <= 16; i++)
    'user-$i': SenderProfile(displayName: 'Thành viên $i'),
  'huyen': const SenderProfile(displayName: 'Huyền Trần'),
};

Widget _chipApp({
  required List<SenderOption> options,
  required ValueChanged<String?> onSelected,
  String? selectedId,
  double paneWidth = 330,
  Alignment paneAlignment = Alignment.topLeft,
  FocusNode? otherInputFocus,
}) {
  return MaterialApp(
    locale: const Locale('vi'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      // Đứng thay ô soạn tin của app thật — thứ thường đang giữ focus lúc
      // người dùng mở bộ lọc.
      bottomNavigationBar: TextField(focusNode: otherInputFocus),
      // Bề rộng panel "Tìm kiếm trong trò chuyện" trên PC như ảnh khách gửi.
      body: Align(
        alignment: paneAlignment,
        child: SizedBox(
          width: paneWidth,
          child: Row(
            children: [
              Flexible(
                child: SenderFilterChip(
                  options: options,
                  selectedId: selectedId,
                  onSelected: onSelected,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('buildSenderOptions', () {
    test('Nhóm 18 thành viên → đủ 18 lựa chọn, "Bạn" đứng đầu', () {
      final options = buildSenderOptions(
        profiles: _roomOf18Members(),
        myUserId: _myUserId,
        myAvatar: null,
        youLabel: 'Bạn',
      );

      expect(options, hasLength(18));
      expect(options.first.id, _myUserId);
      expect(options.first.label, 'Bạn');
      expect(
        options.where((o) => o.id == _myUserId),
        hasLength(1),
        reason: 'chính mình chỉ xuất hiện một lần, dưới nhãn "Bạn"',
      );
    });

    test('Hồ sơ chưa tải xong → vẫn có lựa chọn "Bạn"', () {
      final options = buildSenderOptions(
        profiles: const {},
        myUserId: _myUserId,
        myAvatar: null,
        youLabel: 'Bạn',
      );

      expect(options.map((o) => o.label), ['Bạn']);
    });
  });

  group('SenderFilterChip — nhóm đông', () {
    late List<SenderOption> options;

    setUp(() {
      options = buildSenderOptions(
        profiles: _roomOf18Members(),
        myUserId: _myUserId,
        myAvatar: null,
        youLabel: 'Bạn',
      );
    });

    testWidgets('Gõ tên không dấu "huyen" → còn đúng "Huyền Trần"', (
      tester,
    ) async {
      // given
      await tester.pumpWidget(_chipApp(options: options, onSelected: (_) {}));
      await tester.tap(find.text('Người gửi'));
      await tester.pumpAndSettle();

      // when
      await tester.enterText(_popupSearchBox, 'huyen');
      await tester.pumpAndSettle();

      // then
      expect(find.text('Huyền Trần'), findsOneWidget);
      expect(find.text('Thành viên 1'), findsNothing);
    });

    testWidgets('Cuộn tới cuối danh sách → thấy người thứ 18 và chọn được', (
      tester,
    ) async {
      // given
      String? pickedId;
      await tester.pumpWidget(
        _chipApp(options: options, onSelected: (id) => pickedId = id),
      );
      await tester.tap(find.text('Người gửi'));
      await tester.pumpAndSettle();

      // when
      await tester.scrollUntilVisible(
        find.text('Huyền Trần'),
        200,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.text('Huyền Trần'));
      await tester.pumpAndSettle();

      // then
      expect(pickedId, 'huyen');
      expect(_popupSearchBox, findsNothing, reason: 'popup đã đóng');
    });
  });

  group('SenderFilterChip — đóng popup & bỏ lọc', () {
    late List<SenderOption> options;
    var calls = <String?>[];

    setUp(() {
      calls = [];
      options = buildSenderOptions(
        profiles: _roomOf18Members(),
        myUserId: _myUserId,
        myAvatar: null,
        youLabel: 'Bạn',
      );
    });

    Future<void> openMenu(
      WidgetTester tester, {
      String? selectedId,
      FocusNode? otherInputFocus,
    }) async {
      await tester.pumpWidget(
        _chipApp(
          options: options,
          selectedId: selectedId,
          onSelected: calls.add,
          otherInputFocus: otherInputFocus,
        ),
      );
      otherInputFocus?.requestFocus();
      await tester.pump();
      await tester.tap(find.byType(SenderFilterChip));
      await tester.pumpAndSettle();
    }

    testWidgets('Bấm ra ngoài popup → đóng, không đổi bộ lọc', (tester) async {
      await openMenu(tester);

      await tester.tapAt(const Offset(700, 500));
      await tester.pumpAndSettle();

      expect(_popupSearchBox, findsNothing);
      expect(calls, isEmpty);
    });

    testWidgets(
      'PC: ô soạn tin đang giữ focus → mở popup vẫn gõ tìm được, Esc đóng',
      (tester) async {
        final composerFocus = FocusNode();
        addTearDown(composerFocus.dispose);
        await openMenu(tester, otherInputFocus: composerFocus);

        expect(_hasFocus(tester, _popupSearchBox), isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        expect(_popupSearchBox, findsNothing);
        expect(calls, isEmpty);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.windows,
        TargetPlatform.macOS,
        TargetPlatform.linux,
      }),
    );

    testWidgets(
      'Điện thoại: mở popup không tự bật bàn phím',
      (tester) async {
        await openMenu(tester);

        expect(_hasFocus(tester, _popupSearchBox), isFalse);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    testWidgets('Tablet: nút Back → chỉ đóng popup, không rời màn', (
      tester,
    ) async {
      await openMenu(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(_popupSearchBox, findsNothing);
      expect(find.byType(SenderFilterChip), findsOneWidget);
      expect(calls, isEmpty);
    });

    testWidgets('Đang lọc theo 1 người → chip hiện tên người đó', (
      tester,
    ) async {
      await tester.pumpWidget(
        _chipApp(options: options, selectedId: 'huyen', onSelected: calls.add),
      );

      expect(find.text('Huyền Trần'), findsOneWidget);
      expect(find.text('Người gửi'), findsNothing);
    });

    testWidgets('Đang lọc → chọn "Bỏ lọc" → trả null', (tester) async {
      await openMenu(tester, selectedId: 'huyen');

      await tester.tap(find.text('Bỏ lọc'));
      await tester.pumpAndSettle();

      expect(calls, [null]);
    });

    testWidgets('Chọn lại đúng người đang lọc → không gọi lại', (tester) async {
      await openMenu(tester, selectedId: _myUserId);

      await tester.tap(find.text('Bạn').last);
      await tester.pumpAndSettle();

      expect(calls, isEmpty);
      expect(_popupSearchBox, findsNothing, reason: 'popup vẫn đóng');
    });

    testWidgets('Gõ tên không ai khớp → hiện "Không tìm thấy kết quả"', (
      tester,
    ) async {
      await openMenu(tester);

      await tester.enterText(_popupSearchBox, 'zzz');
      await tester.pumpAndSettle();

      expect(find.text('Không tìm thấy kết quả'), findsOneWidget);
    });

    testWidgets('Gõ có dấu "Thành viên 1" → khớp cả 1, 10–16', (tester) async {
      await openMenu(tester);

      await tester.enterText(_popupSearchBox, 'Thành viên 1');
      await tester.pumpAndSettle();

      // ListView dựng lười (dòng ngoài khung chưa build) → đếm theo delegate.
      final list = tester.widget<ListView>(find.byType(ListView));
      expect(
        list.childrenDelegate.estimatedChildCount,
        8,
        reason: 'Thành viên 1 và 10–16 khớp; Bạn, 2–9, Huyền thì không',
      );
      expect(find.text('Thành viên 2'), findsNothing);
    });

    testWidgets('Panel hẹp + tên dài đang chọn → không tràn layout', (
      tester,
    ) async {
      final longName = 'Nguyễn Thị Phương Thảo Phòng Kế Toán Tổng Hợp ' * 2;
      final withLongName = [
        ...options,
        SenderOption(id: 'long', label: longName, avatarSeed: 'long'),
      ];
      await tester.pumpWidget(
        _chipApp(
          options: withLongName,
          selectedId: 'long',
          onSelected: calls.add,
          paneWidth: 160,
        ),
      );
      await tester.tap(find.byType(SenderFilterChip));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('SenderFilterChip — vị trí popup trong cửa sổ', () {
    late List<SenderOption> options;

    setUp(() {
      options = buildSenderOptions(
        profiles: _roomOf18Members(),
        myUserId: _myUserId,
        myAvatar: null,
        youLabel: 'Bạn',
      );
    });

    Rect popupRect(WidgetTester tester) => tester.getRect(
      find
          .ancestor(of: find.byType(ListView), matching: find.byType(Material))
          .first,
    );

    testWidgets('Chip sát mép phải (panel tìm kiếm PC) → popup không tràn', (
      tester,
    ) async {
      // given — panel hẹp hơn popup, dính mép phải cửa sổ 800px
      await tester.pumpWidget(
        _chipApp(
          options: options,
          onSelected: (_) {},
          paneWidth: 120,
          paneAlignment: Alignment.topRight,
        ),
      );

      // when
      await tester.tap(find.byType(SenderFilterChip));
      await tester.pumpAndSettle();

      // then
      final window = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(popupRect(tester).right, lessThanOrEqualTo(window.width));
      expect(popupRect(tester).left, greaterThanOrEqualTo(0));
    });

    testWidgets('Cửa sổ thấp → popup co lại, không tràn mép dưới', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 320);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_chipApp(options: options, onSelected: (_) {}));

      await tester.tap(find.byType(SenderFilterChip));
      await tester.pumpAndSettle();

      expect(popupRect(tester).bottom, lessThanOrEqualTo(320));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets(
    'DM: ô soạn tin đang giữ focus → Esc vẫn đóng popup',
    (tester) async {
      final composerFocus = FocusNode();
      addTearDown(composerFocus.dispose);
      final dmOptions = buildSenderOptions(
        profiles: const {'peer': SenderProfile(displayName: 'Oanh Lê')},
        myUserId: _myUserId,
        myAvatar: null,
        youLabel: 'Bạn',
      );
      await tester.pumpWidget(
        _chipApp(
          options: dmOptions,
          onSelected: (_) {},
          otherInputFocus: composerFocus,
        ),
      );
      composerFocus.requestFocus();
      await tester.pump();
      await tester.tap(find.byType(SenderFilterChip));
      await tester.pumpAndSettle();
      expect(find.text('Oanh Lê'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.text('Oanh Lê'), findsNothing);
    },
    variant: const TargetPlatformVariant({TargetPlatform.windows}),
  );

  testWidgets('DM (2 người) → không hiện ô tìm tên', (tester) async {
    final dmOptions = buildSenderOptions(
      profiles: const {
        _myUserId: SenderProfile(displayName: 'Ngô Văn Phiên'),
        'peer': SenderProfile(displayName: 'Oanh Lê'),
      },
      myUserId: _myUserId,
      myAvatar: null,
      youLabel: 'Bạn',
    );
    await tester.pumpWidget(_chipApp(options: dmOptions, onSelected: (_) {}));
    await tester.tap(find.text('Người gửi'));
    await tester.pumpAndSettle();

    expect(_popupSearchBox, findsNothing);
    expect(find.text('Oanh Lê'), findsOneWidget);
  });
}
