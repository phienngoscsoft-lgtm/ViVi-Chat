// Danh sách thành viên nhóm đánh dấu người đã bị khoá tài khoản.
//
// Điều đáng khoá lại: nhãn "Đã khoá" lấn lên chức danh (biết nhắn cho người này
// cũng vô ích quan trọng hơn biết họ là phó nhóm), và người bình thường vẫn giữ
// nguyên dòng phụ cũ.
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/room.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/features/chat/room/room_state.dart';
import 'package:chat_frontend/features/chat/room/widgets/room_members_list_view.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _FakeRoomRepository extends Mock implements RoomRepository {}

class _FakeAuthStorage extends Mock implements AuthStorage {}

const _roomId = 'c_room_locked';
const _ownerId = 'u_owner';

RoomMember _member(String id, String name, String role, {bool active = true}) =>
    RoomMember(
      userId: id,
      username: name.toLowerCase(),
      displayName: name,
      avatar: null,
      role: role,
      joinedAt: DateTime(2026, 9, 1),
      active: active,
    );

final _info = ConversationInfo(
  conversationId: _roomId,
  type: 'room',
  name: 'Nhóm dự án',
  myRole: 'admin',
  createdBy: _ownerId,
  amIOwner: true,
  isPinned: false,
  mediaCount: 0,
  fileCount: 0,
  linkCount: 0,
);

void main() {
  late _FakeRoomRepository repository;
  late _FakeAuthStorage authStorage;

  setUp(() {
    repository = _FakeRoomRepository();
    authStorage = _FakeAuthStorage();
    when(() => authStorage.readUserId()).thenAnswer((_) async => _ownerId);
  });

  Future<void> pumpView(WidgetTester tester, List<RoomMember> members) async {
    when(
      () => repository.listRoomMembers(_roomId),
    ).thenAnswer((_) async => members);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          roomRepositoryProvider.overrideWithValue(repository),
          authStorageProvider.overrideWithValue(authStorage),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(body: RoomMembersListView(info: _info)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Thành viên bị khoá → hiện nhãn "Đã khoá"', (tester) async {
    await pumpView(tester, [
      _member(_ownerId, 'An', 'admin'),
      _member('u_bich', 'Bích', 'member', active: false),
    ]);

    expect(find.text('Bích'), findsOneWidget);
    expect(find.text('Đã khoá'), findsOneWidget);
  });

  testWidgets('Nhãn "Đã khoá" lấn lên chức danh phó nhóm', (tester) async {
    await pumpView(tester, [
      _member(_ownerId, 'An', 'admin'),
      _member('u_bich', 'Bích', 'admin', active: false),
    ]);

    expect(find.text('Đã khoá'), findsOneWidget);
    expect(
      find.text('Phó nhóm'),
      findsNothing,
      reason:
          'chức danh của một tài khoản đã khoá không còn là thông tin hữu ích',
    );
  });

  testWidgets('Mọi người còn hoạt động → không nhãn nào, dòng phụ như cũ', (
    tester,
  ) async {
    await pumpView(tester, [
      _member(_ownerId, 'An', 'admin'),
      _member('u_bich', 'Bích', 'member'),
    ]);

    expect(find.text('Đã khoá'), findsNothing);
    expect(find.text('@bích'), findsOneWidget);
  });
}
