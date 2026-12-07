import 'package:chat_frontend/data/models/blocked_member.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/room.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/features/chat/room/room_state.dart';
import 'package:chat_frontend/features/chat/room/widgets/room_blocked_view.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _FakeRoomRepository extends Mock implements RoomRepository {}

const _roomId = 'c_room_block_test';
const _ownerId = 'u_owner';

BlockedMember _blockedMember(String id, String name) => BlockedMember(
  userId: id,
  username: name.toLowerCase(),
  displayName: name,
  avatar: null,
  blockedBy: _ownerId,
  blockedByName: 'Owner',
  blockedAt: DateTime(2026, 8, 1),
);

RoomMember _member(String id, String name, String role) => RoomMember(
  userId: id,
  username: name.toLowerCase(),
  displayName: name,
  avatar: null,
  role: role,
  joinedAt: DateTime(2026, 8, 1),
);

ConversationInfo _info({required bool amIAdmin}) => ConversationInfo(
  conversationId: _roomId,
  type: 'room',
  name: 'Nhóm thử nghiệm',
  myRole: amIAdmin ? 'admin' : 'member',
  createdBy: _ownerId,
  amIOwner: amIAdmin,
  isPinned: false,
  mediaCount: 0,
  fileCount: 0,
  linkCount: 0,
);

void main() {
  late _FakeRoomRepository repository;

  setUp(() {
    repository = _FakeRoomRepository();
    when(
      () => repository.listBlockedMembers(_roomId),
    ).thenAnswer((_) async => []);
    when(() => repository.listRoomMembers(_roomId)).thenAnswer(
      (_) async => [
        _member(_ownerId, 'Owner', 'admin'),
        _member('u_bob', 'Bob', 'member'),
      ],
    );
  });

  Future<void> pumpView(WidgetTester tester, {bool amIAdmin = true}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [roomRepositoryProvider.overrideWithValue(repository)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: RoomBlockedView(info: _info(amIAdmin: amIAdmin)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Hiển thị empty state và nút Thêm vào danh sách chặn khi chưa có ai bị chặn',
    (tester) async {
      await pumpView(tester, amIAdmin: true);

      expect(find.text('Chặn khỏi nhóm'), findsOneWidget);
      expect(
        find.text(
          'Những người đã bị chặn không thể tham gia lại nhóm, trừ khi được trưởng, phó nhóm bỏ chặn hoặc thêm lại vào nhóm.',
        ),
        findsOneWidget,
      );
      expect(find.text('Thêm vào danh sách chặn'), findsOneWidget);
    },
  );

  testWidgets('Hiển thị danh sách khi có người bị chặn và nút Bỏ chặn', (
    tester,
  ) async {
    when(() => repository.listBlockedMembers(_roomId)).thenAnswer(
      (_) async => [_blockedMember('u_blocked_1', 'Người Bị Chặn 1')],
    );

    await pumpView(tester, amIAdmin: true);

    expect(find.text('Danh sách bị chặn (1)'), findsOneWidget);
    expect(find.text('Người Bị Chặn 1'), findsOneWidget);
    expect(find.text('Bỏ chặn'), findsOneWidget);
  });

  testWidgets('Mở popup Thêm vào danh sách chặn và chọn thành viên để chặn', (
    tester,
  ) async {
    await pumpView(tester, amIAdmin: true);

    await tester.tap(find.text('Thêm vào danh sách chặn'));
    await tester.pumpAndSettle();

    // Dialog xuất hiện với ô tìm kiếm và danh sách Bob
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Tìm kiếm thành viên'), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);
    expect(find.text('Chặn thành viên'), findsOneWidget);
  });
}
