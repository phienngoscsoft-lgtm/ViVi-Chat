// Subview "Trưởng & phó nhóm" — lối vào đúng tên gọi cho việc bổ nhiệm.
//
// Điều đáng khoá lại: chỉ liệt kê người ĐANG giữ vai trò, trưởng nhóm không gỡ
// được ở đây, và thành viên thường chỉ xem chứ không bổ nhiệm được ai.
import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/room.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/features/chat/room/room_state.dart';
import 'package:chat_frontend/features/chat/room/widgets/room_leaders_view.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _FakeRoomRepository extends Mock implements RoomRepository {}

/// Đổi vai trò xong màn hình đồng bộ lại danh sách hội thoại; danh sách rỗng là
/// đủ, bài test này không kiểm nội dung danh sách.
class _FakeConversationRepository extends Mock
    implements ConversationRepository {}

const _roomId = 'c_room029';
const _ownerId = 'u_owner';

RoomMember _member(String id, String name, String role) => RoomMember(
  userId: id,
  username: name.toLowerCase(),
  displayName: name,
  avatar: null,
  role: role,
  joinedAt: DateTime(2026, 8, 1),
);

final _members = [
  _member(_ownerId, 'An (trưởng nhóm)', 'admin'),
  _member('u_deputy', 'Bình (phó nhóm)', 'admin'),
  _member('u_member1', 'Chi', 'member'),
  _member('u_member2', 'Dũng', 'member'),
];

ConversationInfo _info({required bool amIAdmin, bool amIOwner = true}) =>
    ConversationInfo(
      conversationId: _roomId,
      type: 'room',
      name: 'Nhóm thử nghiệm',
      myRole: amIAdmin ? 'admin' : 'member',
      createdBy: _ownerId,
      amIOwner: amIOwner,
      isPinned: false,
      mediaCount: 0,
      fileCount: 0,
      linkCount: 0,
    );

void main() {
  late _FakeRoomRepository repository;
  late _FakeConversationRepository conversations;

  setUp(() {
    repository = _FakeRoomRepository();
    conversations = _FakeConversationRepository();
    when(() => conversations.getCachedConversationsSync()).thenReturn(const []);
    when(
      () => conversations.syncConversationsDirect(),
    ).thenAnswer((_) async => const []);
    when(
      () => repository.listRoomMembers(_roomId),
    ).thenAnswer((_) async => _members);
  });

  /// Dialog mở CHỒNG lên màn nền nên tên người xuất hiện hai lần; mọi assertion
  /// và thao tác trong dialog phải giới hạn vào cây con của nó.
  Finder inDialog(String text) =>
      find.descendant(of: find.byType(Dialog), matching: find.text(text));

  Future<void> pumpView(
    WidgetTester tester, {
    bool amIAdmin = true,
    bool amIOwner = true,
    String myUserId = _ownerId,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          roomRepositoryProvider.overrideWithValue(repository),
          conversationRepositoryProvider.overrideWithValue(conversations),
          myUserIdProvider.overrideWith((ref) async => myUserId),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: RoomLeadersView(
              info: _info(amIAdmin: amIAdmin, amIOwner: amIOwner),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Liệt kê đúng trưởng nhóm và phó nhóm, bỏ qua thành viên thường',
    (tester) async {
      await pumpView(tester);

      expect(find.text('An (trưởng nhóm)'), findsOneWidget);
      expect(find.text('Bình (phó nhóm)'), findsOneWidget);
      expect(
        find.text('Chi'),
        findsNothing,
        reason: 'màn này chỉ nói về người đang giữ vai trò',
      );
      expect(find.text('Phó nhóm (1)'), findsOneWidget);
    },
  );

  testWidgets('Trưởng nhóm không có nút gỡ — đổi trưởng nhóm là luồng riêng', (
    tester,
  ) async {
    await pumpView(tester);

    // Đúng một nút "Gỡ", và nó thuộc về phó nhóm chứ không phải trưởng nhóm.
    expect(find.text('Gỡ'), findsOneWidget);
    final ownerRow = find.ancestor(
      of: find.text('An (trưởng nhóm)'),
      matching: find.byType(Row),
    );
    expect(
      find.descendant(of: ownerRow.first, matching: find.text('Gỡ')),
      findsNothing,
    );
  });

  testWidgets('Gỡ phó nhóm → gọi đổi vai trò về "member"', (tester) async {
    when(
      () => repository.changeMemberRole(_roomId, 'u_deputy', 'member'),
    ).thenAnswer((_) async => _member('u_deputy', 'Bình (phó nhóm)', 'member'));
    await pumpView(tester);

    await tester.tap(find.text('Gỡ'));
    await tester.pumpAndSettle();

    verify(
      () => repository.changeMemberRole(_roomId, 'u_deputy', 'member'),
    ).called(1);

    // AppToast đặt hẹn giờ tự tắt ~1.8s; không chạy hết thì test kết thúc với
    // timer còn treo và framework báo lỗi.
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets(
    'Điều chỉnh phó nhóm → dialog mở với phó nhóm hiện tại đã tick sẵn',
    (tester) async {
      await pumpView(tester);

      await tester.tap(find.text('Thêm phó nhóm'));
      await tester.pumpAndSettle();

      expect(find.text('Tìm kiếm thành viên'), findsOneWidget);
      // Mọi thành viên trừ trưởng nhóm đều là ứng viên.
      expect(inDialog('Bình (phó nhóm)'), findsOneWidget);
      expect(inDialog('Chi'), findsOneWidget);
      expect(inDialog('Dũng'), findsOneWidget);
      expect(
        inDialog('An (trưởng nhóm)'),
        findsNothing,
        reason: 'trưởng nhóm không nằm trong tập phó nhóm điều chỉnh được',
      );
      // Chưa đổi gì thì "Xác nhận" chưa bấm được.
      final confirm = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Xác nhận'),
      );
      expect(confirm.onPressed, isNull);
    },
  );

  testWidgets(
    'Tick một người và bỏ tick một người → chỉ gọi đúng hai thay đổi',
    (tester) async {
      when(
        () => repository.changeMemberRole(_roomId, 'u_member1', 'admin'),
      ).thenAnswer((_) async => _member('u_member1', 'Chi', 'admin'));
      when(
        () => repository.changeMemberRole(_roomId, 'u_deputy', 'member'),
      ).thenAnswer(
        (_) async => _member('u_deputy', 'Bình (phó nhóm)', 'member'),
      );
      await pumpView(tester);

      await tester.tap(find.text('Thêm phó nhóm'));
      await tester.pumpAndSettle();

      await tester.tap(inDialog('Chi')); // bổ nhiệm
      await tester.tap(inDialog('Bình (phó nhóm)')); // gỡ
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();

      verify(
        () => repository.changeMemberRole(_roomId, 'u_member1', 'admin'),
      ).called(1);
      verify(
        () => repository.changeMemberRole(_roomId, 'u_deputy', 'member'),
      ).called(1);
      verifyNever(
        () => repository.changeMemberRole(_roomId, 'u_member2', any()),
      );
      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets('Tìm kiếm lọc danh sách trong dialog', (tester) async {
    await pumpView(tester);

    await tester.tap(find.text('Thêm phó nhóm'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'dũng');
    await tester.pumpAndSettle();

    expect(inDialog('Dũng'), findsOneWidget);
    expect(inDialog('Chi'), findsNothing);
  });

  testWidgets('Bấm Hủy → không đổi vai trò của ai', (tester) async {
    await pumpView(tester);

    await tester.tap(find.text('Thêm phó nhóm'));
    await tester.pumpAndSettle();
    await tester.tap(inDialog('Chi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();

    verifyNever(() => repository.changeMemberRole(any(), any(), any()));
  });

  testWidgets(
    'Thành viên thường chỉ xem: không có nút gỡ, không có nút bổ nhiệm',
    (tester) async {
      await pumpView(tester, amIAdmin: false);

      expect(find.text('An (trưởng nhóm)'), findsOneWidget);
      expect(find.text('Gỡ'), findsNothing);
      expect(find.text('Thêm phó nhóm'), findsNothing);
      expect(find.text('Chuyển quyền trưởng nhóm'), findsNothing);
    },
  );

  testWidgets(
    'Phó nhóm không thấy nút chuyển quyền — đó là việc của trưởng nhóm',
    (tester) async {
      await pumpView(tester, amIAdmin: true, amIOwner: false);

      expect(find.text('Thêm phó nhóm'), findsOneWidget);
      expect(find.text('Chuyển quyền trưởng nhóm'), findsNothing);
    },
  );

  group('Phó nhóm không đụng được phó nhóm khác (backend trả 403)', () {
    const myDeputyId = 'u_me';

    setUp(() {
      when(() => repository.listRoomMembers(_roomId)).thenAnswer(
        (_) async => [
          ..._members,
          _member(myDeputyId, 'Em (tôi, phó nhóm)', 'admin'),
        ],
      );
    });

    Future<void> pumpAsDeputy(WidgetTester tester) =>
        pumpView(tester, amIAdmin: true, amIOwner: false, myUserId: myDeputyId);

    testWidgets('Chỉ có nút "Gỡ" ở dòng của chính mình', (tester) async {
      await pumpAsDeputy(tester);

      expect(find.text('Gỡ'), findsOneWidget);
      final otherDeputyRow = find.ancestor(
        of: find.text('Bình (phó nhóm)'),
        matching: find.byType(Row),
      );
      expect(
        find.descendant(of: otherDeputyRow.first, matching: find.text('Gỡ')),
        findsNothing,
        reason: 'phó nhóm khác chỉ trưởng nhóm gỡ được',
      );
    });

    testWidgets('Dialog điều chỉnh không liệt kê phó nhóm khác', (
      tester,
    ) async {
      await pumpAsDeputy(tester);

      await tester.tap(find.text('Thêm phó nhóm'));
      await tester.pumpAndSettle();

      expect(inDialog('Bình (phó nhóm)'), findsNothing);
      expect(
        inDialog('Em (tôi, phó nhóm)'),
        findsOneWidget,
        reason: 'phó nhóm tự thôi chức được',
      );
      expect(inDialog('Chi'), findsOneWidget);
      expect(inDialog('Dũng'), findsOneWidget);
    });
  });

  testWidgets('Trưởng nhóm chọn người rồi xác nhận → gọi chuyển quyền', (
    tester,
  ) async {
    when(
      () => repository.transferRoomOwnership(_roomId, 'u_member1'),
    ).thenAnswer(
      (_) async => Room(
        id: _roomId,
        name: 'Nhóm thử nghiệm',
        avatar: null,
        memberCount: 4,
        myRole: 'admin',
        createdBy: 'u_member1',
        createdAt: DateTime(2026, 8, 1),
      ),
    );
    await pumpView(tester);

    await tester.tap(find.text('Chuyển quyền trưởng nhóm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chi'));
    await tester.pumpAndSettle();
    // Dialog chọn người xác nhận bằng "Tiếp tục"; bước xác nhận cuối mới là
    // "Chuyển quyền" — thao tác một chiều nên cố ý có hai bước.
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chuyển quyền'));
    await tester.pumpAndSettle();

    verify(
      () => repository.transferRoomOwnership(_roomId, 'u_member1'),
    ).called(1);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Nhóm chưa có phó nhóm → nói rõ thay vì để trống', (
    tester,
  ) async {
    when(() => repository.listRoomMembers(_roomId)).thenAnswer(
      (_) async => [
        _member(_ownerId, 'An (trưởng nhóm)', 'admin'),
        _member('u_member1', 'Chi', 'member'),
      ],
    );
    await pumpView(tester);

    expect(find.text('Nhóm chưa có phó nhóm nào.'), findsOneWidget);
    expect(find.text('Phó nhóm (0)'), findsOneWidget);
  });
}
