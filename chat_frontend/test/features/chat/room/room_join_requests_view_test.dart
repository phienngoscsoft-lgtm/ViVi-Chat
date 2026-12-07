// Feature 037 — Màn "Duyệt thành viên".
//
// Ba hành vi quyết định màn này dùng được trong nhóm nhiều quản trị viên: bấm
// đúng người, báo rõ khi người khác đã xử lý trước, và tài khoản đã khoá thì
// chỉ còn từ chối được.
import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/room_join_request.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/features/chat/room/widgets/room_join_requests_view.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

class _FakeRoomRepository extends Mock implements RoomRepository {}

const _roomId = 'c_room037';

ConversationInfo _roomInfo({required String myRole}) => ConversationInfo(
  conversationId: _roomId,
  type: 'room',
  name: 'Nhóm 037',
  myRole: myRole,
  isPinned: false,
  mediaCount: 0,
  fileCount: 0,
  linkCount: 0,
);

RoomJoinRequest _request(String userId, {bool active = true}) =>
    RoomJoinRequest(
      userId: userId,
      username: userId,
      displayName: 'Người $userId',
      accountActive: active,
      requestedById: 'u_member',
      requestedByName: 'Thành viên A',
      requestedAt: DateTime(2026, 9, 25, 9, 30),
    );

void main() {
  late _FakeRoomRepository repository;

  setUp(() => repository = _FakeRoomRepository());

  Future<void> pumpView(WidgetTester tester, {required String myRole}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          roomRepositoryProvider.overrideWithValue(repository),
          currentAccountIdProvider.overrideWithValue('u_me'),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: RoomJoinRequestsView(info: _roomInfo(myRole: myRole)),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('Hiện người được đề xuất kèm tên người đề xuất', (tester) async {
    when(
      () => repository.listJoinRequests(_roomId),
    ).thenAnswer((_) async => [_request('u_x')]);

    await pumpView(tester, myRole: 'admin');

    expect(find.text('Người u_x'), findsOneWidget);
    expect(find.textContaining('Do Thành viên A thêm'), findsOneWidget);
    expect(find.text('Đang chờ duyệt (1)'), findsOneWidget);
  });

  testWidgets('Bấm Duyệt → gọi duyệt đúng người rồi nạp lại danh sách', (
    tester,
  ) async {
    var calls = 0;
    when(() => repository.listJoinRequests(_roomId)).thenAnswer(
      (_) async => calls++ == 0 ? [_request('u_x')] : <RoomJoinRequest>[],
    );
    when(
      () => repository.approveJoinRequest(_roomId, 'u_x'),
    ).thenAnswer((_) async {});

    await pumpView(tester, myRole: 'admin');
    await tester.tap(find.text('Duyệt'));
    await tester.pump();
    await tester.pump();

    verify(() => repository.approveJoinRequest(_roomId, 'u_x')).called(1);
    expect(find.text('Người u_x'), findsNothing);
    // Toast tự ẩn sau vài giây — chạy hết timer để test không để lại Pending timers.
    await tester.pump(const Duration(seconds: 5));
  });

  // FR-015: quản trị viên khác đã xử lý trước.
  testWidgets('Server báo đã xử lý (409) → báo rõ và nạp lại danh sách', (
    tester,
  ) async {
    var calls = 0;
    when(() => repository.listJoinRequests(_roomId)).thenAnswer((_) async {
      calls++;
      return [_request('u_x')];
    });
    when(() => repository.rejectJoinRequest(_roomId, 'u_x')).thenThrow(
      ApiException(
        409,
        'JOIN_REQUEST_ALREADY_HANDLED',
        'Yêu cầu này đã được xử lý',
      ),
    );

    await pumpView(tester, myRole: 'admin');
    await tester.tap(find.text('Từ chối'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Yêu cầu này đã được xử lý'), findsOneWidget);
    expect(calls, 2, reason: 'phải nạp lại để danh sách khớp server');
    // Toast tự ẩn sau vài giây — chạy hết timer để test không để lại Pending timers.
    await tester.pump(const Duration(seconds: 5));
  });

  // FR-020: tài khoản đã khoá chỉ còn từ chối được.
  testWidgets('Tài khoản đã khoá → không có nút Duyệt, vẫn có Từ chối', (
    tester,
  ) async {
    when(
      () => repository.listJoinRequests(_roomId),
    ).thenAnswer((_) async => [_request('u_x', active: false)]);

    await pumpView(tester, myRole: 'admin');

    expect(find.text('Duyệt'), findsNothing);
    expect(find.text('Từ chối'), findsOneWidget);
    expect(find.textContaining('Tài khoản đã khoá'), findsOneWidget);
  });

  testWidgets('Thành viên thường mở màn → chỉ xem, không có nút xử lý', (
    tester,
  ) async {
    when(
      () => repository.listJoinRequests(_roomId),
    ).thenAnswer((_) async => [_request('u_x')]);

    await pumpView(tester, myRole: 'member');

    expect(find.text('Người u_x'), findsOneWidget);
    expect(find.text('Duyệt'), findsNothing);
    expect(find.text('Từ chối'), findsNothing);
  });
}
