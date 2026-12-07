// Hộp thoại khoá tài khoản — chỗ admin chỉ định ai thay làm trưởng nhóm.
//
// Điều đáng khoá lại: mặc định phải là gợi ý của server (bấm xác nhận ngay cũng ra
// hành vi cũ), admin đổi được lựa chọn, và nhóm không còn ai thì nói rõ thay vì im.
import 'dart:async';

import 'package:chat_frontend/data/admin_user_repository.dart';
import 'package:chat_frontend/features/admin/deactivate_user_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

SuccessorCandidate _candidate(
  String id,
  String name, {
  bool isDeputy = false,
  bool active = true,
}) => SuccessorCandidate(
  userId: id,
  displayName: name,
  username: id,
  isDeputy: isDeputy,
  active: active,
);

final _roomWithCandidates = OwnedRoom(
  roomId: 'c_room1',
  name: 'Nhóm dự án',
  memberCount: 3,
  defaultSuccessorId: 'u_binh',
  candidates: [
    _candidate('u_binh', 'Bình', isDeputy: true),
    _candidate('u_chi', 'Chi'),
  ],
);

/// Nhóm đông để kiểm ngưỡng hiện ô tìm kiếm (>= 8 ứng viên).
final _crowdedRoom = OwnedRoom(
  roomId: 'c_crowded',
  name: 'Nhóm toàn công ty',
  memberCount: 11,
  defaultSuccessorId: 'u_0',
  candidates: [for (var i = 0; i < 10; i++) _candidate('u_$i', 'Người số $i')],
);

final _strandedRoom = OwnedRoom(
  roomId: 'c_alone',
  name: 'Nhóm một mình',
  memberCount: 1,
  defaultSuccessorId: null,
  candidates: const [],
);

void main() {
  late DeactivateUserDecision? decision;

  /// [keyboardHeight] mô phỏng bàn phím ảo đang che phần dưới màn hình — đúng lúc
  /// hộp thoại dễ tràn nhất.
  Future<void> pumpDialog(
    WidgetTester tester,
    List<OwnedRoom> ownedRooms, {
    Size screenSize = const Size(1280, 900),
    double keyboardHeight = 0,
    Future<List<OwnedRoom>>? ownedRoomsFuture,
  }) async {
    decision = null;
    // Phải đặt trên `tester.view`, không phải bọc MediaQuery quanh body: hộp thoại
    // sống trong Overlay của MaterialApp, nằm TRÊN body, nên một MediaQuery bọc
    // trong body không với tới nó — bọc kiểu đó thì test xanh cả khi bố cục tràn.
    tester.view.physicalSize = screenSize;
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewInsets = FakeViewPadding(bottom: keyboardHeight);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                decision = await showDeactivateUserDialog(
                  context: context,
                  displayName: 'An',
                  username: 'an',
                  ownedRooms: ownedRoomsFuture ?? Future.value(ownedRooms),
                );
              },
              child: const Text('mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    // Không pumpAndSettle: khi danh sách nhóm còn đang tải, vòng quay chạy vô tận
    // nên settle không bao giờ về. Hai nhịp pump là đủ cho animation mở hộp thoại.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  testWidgets('Không làm trưởng nhóm nào → chỉ có cảnh báo, không mục chọn', (
    tester,
  ) async {
    await pumpDialog(tester, const []);

    expect(find.text('Khoá tài khoản?'), findsOneWidget);
    expect(find.textContaining('Chuyển quyền trưởng nhóm'), findsNothing);
  });

  testWidgets('Có nhóm → hiện tên nhóm và người sẽ nhận, không cần mở gì thêm', (
    tester,
  ) async {
    await pumpDialog(tester, [_roomWithCandidates]);

    expect(find.text('Chuyển quyền trưởng nhóm (1 nhóm)'), findsOneWidget);
    expect(find.text('Nhóm dự án'), findsOneWidget);
    expect(
      find.text('Bình'),
      findsOneWidget,
      reason:
          'người nhận quyền phải đọc được ngay trên hàng, không phải mở dropdown',
    );
  });

  testWidgets('Tên nhóm trùng nhau vẫn phân biệt được nhờ dòng thành viên', (
    tester,
  ) async {
    await pumpDialog(tester, [_roomWithCandidates]);

    expect(find.text('3 thành viên · Bình, Chi'), findsOneWidget);
  });

  testWidgets('Bấm xác nhận ngay → gửi đúng gợi ý mặc định của server', (
    tester,
  ) async {
    await pumpDialog(tester, [_roomWithCandidates]);

    await tester.tap(find.text('Khoá tài khoản'));
    await tester.pumpAndSettle();

    expect(decision!.successorByRoomId, {'c_room1': 'u_binh'});
  });

  testWidgets('Chạm vào nhóm → mở danh sách chọn, đổi được người kế nhiệm', (
    tester,
  ) async {
    await pumpDialog(tester, [_roomWithCandidates]);

    await tester.tap(find.text('Nhóm dự án'));
    await tester.pumpAndSettle();
    expect(find.text('Trưởng nhóm mới cho "Nhóm dự án"'), findsOneWidget);

    await tester.tap(find.text('Chi'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Khoá tài khoản'));
    await tester.pumpAndSettle();

    expect(decision!.successorByRoomId, {'c_room1': 'u_chi'});
  });

  testWidgets('Nhóm ít người → không có ô tìm kiếm cho chật chỗ', (
    tester,
  ) async {
    await pumpDialog(tester, [_roomWithCandidates]);

    await tester.tap(find.text('Nhóm dự án'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'Tìm thành viên'), findsNothing);
  });

  testWidgets('Nhóm đông người → có ô tìm kiếm, lọc theo tên', (tester) async {
    await pumpDialog(tester, [_crowdedRoom]);

    await tester.tap(find.text('Nhóm toàn công ty'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'số 7');
    await tester.pumpAndSettle();

    expect(find.text('Người số 7'), findsOneWidget);
    expect(find.text('Người số 3'), findsNothing);
  });

  testWidgets('Tìm không ra ai → nói rõ thay vì để danh sách trống trơn', (
    tester,
  ) async {
    await pumpDialog(tester, [_crowdedRoom]);

    await tester.tap(find.text('Nhóm toàn công ty'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'không tồn tại');
    await tester.pumpAndSettle();

    expect(find.text('Không có ai khớp'), findsOneWidget);
  });

  testWidgets('Huỷ → không trả quyết định nào, không khoá ai', (tester) async {
    await pumpDialog(tester, [_roomWithCandidates]);

    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();

    expect(decision, isNull);
  });

  testWidgets('Nhóm không còn ai → gộp thành một dòng, không chiếm chỗ', (
    tester,
  ) async {
    await pumpDialog(tester, [_strandedRoom]);

    expect(
      find.textContaining('chỉ còn mình họ nên giữ nguyên trưởng nhóm'),
      findsOneWidget,
    );
    expect(find.textContaining('Chuyển quyền trưởng nhóm'), findsNothing);

    await tester.tap(find.text('Khoá tài khoản'));
    await tester.pumpAndSettle();

    expect(
      decision!.successorByRoomId,
      isEmpty,
      reason: 'không chỉ định ai thì để server xử theo luật mặc định',
    );
  });

  testWidgets('Ứng viên đang bị khoá → không chọn được, có nói rõ lý do', (
    tester,
  ) async {
    await pumpDialog(tester, [
      OwnedRoom(
        roomId: 'c_room2',
        name: 'Nhóm hỗ trợ',
        memberCount: 3,
        defaultSuccessorId: 'u_chi',
        candidates: [
          _candidate('u_chi', 'Chi'),
          _candidate('u_locked', 'Dũng', active: false),
        ],
      ),
    ]);

    await tester.tap(find.text('Nhóm hỗ trợ'));
    await tester.pumpAndSettle();
    expect(
      find.text('Đang bị khoá — không thể làm trưởng nhóm'),
      findsOneWidget,
    );

    // Chạm vào người bị khoá không đổi được lựa chọn.
    await tester.tap(find.text('Dũng'));
    await tester.pumpAndSettle();
    expect(find.text('Trưởng nhóm mới cho "Nhóm hỗ trợ"'), findsOneWidget);
  });

  group('Màn hình hẹp và bàn phím ảo', () {
    /// Nhiều nhóm + màn hình điện thoại + bàn phím = trường hợp làm tràn bố cục,
    /// hiện dải sọc vàng đen ở chân hộp thoại.
    final manyRooms = [
      for (var i = 0; i < 8; i++)
        OwnedRoom(
          roomId: 'c_$i',
          name: 'Nhóm số $i',
          memberCount: 14,
          defaultSuccessorId: 'u_binh',
          candidates: [
            _candidate('u_binh', 'Bình', isDeputy: true),
            _candidate('u_chi', 'Chi'),
          ],
        ),
    ];

    testWidgets('Điện thoại, nhiều nhóm → không tràn bố cục', (tester) async {
      await pumpDialog(tester, manyRooms, screenSize: const Size(412, 915));

      expect(tester.takeException(), isNull);
      expect(find.text('Khoá tài khoản'), findsOneWidget);
    });

    testWidgets('Bàn phím ảo che nửa màn hình → vẫn không tràn', (
      tester,
    ) async {
      await pumpDialog(
        tester,
        manyRooms,
        screenSize: const Size(412, 915),
        keyboardHeight: 420,
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets('Ô tìm kiếm trong danh sách người, bàn phím lên → không tràn', (
      tester,
    ) async {
      await pumpDialog(tester, [
        _crowdedRoom,
      ], screenSize: const Size(412, 915));

      await tester.tap(find.text('Nhóm toàn công ty'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'số');
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Đóng'), findsOneWidget);
    });
  });

  group('Hộp thoại phải bật lên ngay, không chờ máy chủ', () {
    testWidgets('Máy chủ chưa trả lời → vẫn thấy hộp thoại và nút khoá', (
      tester,
    ) async {
      // Future không bao giờ hoàn tất = máy chủ treo. Trước đây màn quản trị chờ
      // API xong mới mở hộp thoại nên cú bấm thành im lặng hàng chục giây.
      await pumpDialog(
        tester,
        const [],
        ownedRoomsFuture: Completer<List<OwnedRoom>>().future,
      );

      expect(find.text('Khoá tài khoản?'), findsOneWidget);
      expect(
        find.widgetWithText(ElevatedButton, 'Khoá tài khoản'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Đang kiểm tra nhóm'),
        findsOneWidget,
        reason: 'phải nói rõ đang chờ gì, thay vì để một khoảng trống',
      );
    });

    testWidgets('Đang chờ mà vẫn khoá được → server tự chọn người kế nhiệm', (
      tester,
    ) async {
      await pumpDialog(
        tester,
        const [],
        ownedRoomsFuture: Completer<List<OwnedRoom>>().future,
      );

      await tester.tap(find.widgetWithText(ElevatedButton, 'Khoá tài khoản'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(decision!.successorByRoomId, isEmpty);
    });

    testWidgets('API hỏng → hộp thoại vẫn dùng được, không kẹt ở vòng quay', (
      tester,
    ) async {
      // completeError SAU khi hộp thoại đã mở: một Future.error dựng sẵn chưa có ai
      // lắng nghe sẽ nổ thành unhandled error và làm đỏ test vì lý do không liên quan.
      final completer = Completer<List<OwnedRoom>>();
      await pumpDialog(tester, const [], ownedRoomsFuture: completer.future);
      completer.completeError(Exception('500'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Đang kiểm tra nhóm'), findsNothing);
      expect(
        find.widgetWithText(ElevatedButton, 'Khoá tài khoản'),
        findsOneWidget,
      );
    });

    testWidgets('API hỏng → nói rõ là không kiểm tra được, không im lặng', (
      tester,
    ) async {
      final completer = Completer<List<OwnedRoom>>();
      await pumpDialog(tester, const [], ownedRoomsFuture: completer.future);
      completer.completeError(Exception('500'));
      await tester.pumpAndSettle();

      // "Không có nhóm nào" và "không hỏi được" trông giống hệt nhau nếu im lặng,
      // mà hai thứ đó dẫn tới hai quyết định khác hẳn của admin.
      expect(find.textContaining('Không kiểm tra được'), findsOneWidget);
    });

    testWidgets('Thật sự không có nhóm nào → KHÔNG hiện cảnh báo hỏng', (
      tester,
    ) async {
      await pumpDialog(tester, const []);

      expect(find.textContaining('Không kiểm tra được'), findsNothing);
    });

    testWidgets('Danh sách về sau khi mở → hiện ra không cần bấm lại', (
      tester,
    ) async {
      final completer = Completer<List<OwnedRoom>>();
      await pumpDialog(tester, const [], ownedRoomsFuture: completer.future);
      expect(find.text('Nhóm dự án'), findsNothing);

      completer.complete([_roomWithCandidates]);
      await tester.pumpAndSettle();

      expect(find.text('Nhóm dự án'), findsOneWidget);
      expect(find.text('Bình'), findsOneWidget);
    });
  });
}
