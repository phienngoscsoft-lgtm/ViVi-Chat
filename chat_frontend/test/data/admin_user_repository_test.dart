import 'package:chat_frontend/data/admin_user_repository.dart';
import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements ApiClient {}

/// Màn quản trị dựa hoàn toàn vào repository này để phân trang và lọc ở server —
/// test khoá lại query string và cách đọc phản hồi.
void main() {
  late _MockApiClient api;
  late AdminUserRepository repo;

  setUp(() {
    api = _MockApiClient();
    repo = AdminUserRepository(api);
  });

  Map<String, dynamic> userJson({
    String id = 'u_1',
    String username = 'alice',
    String role = 'USER',
    bool active = true,
  }) => {
    'id': id,
    'username': username,
    'displayName': 'Alice',
    'avatar': null,
    'department': null,
    'jobTitle': null,
    'workEmail': null,
    'role': role,
    'active': active,
  };

  group('listUsers', () {
    test('mặc định lọc ACTIVE, gửi limit/offset và bỏ query rỗng', () async {
      when(() => api.get(any())).thenAnswer(
        (_) async => {
          'items': [userJson()],
          'total': 1,
          'offset': 0,
          'limit': 30,
          'hasMore': false,
        },
      );

      final page = await repo.listUsers();

      verify(
        () => api.get('/api/users?status=ACTIVE&limit=30&offset=0'),
      ).called(1);
      expect(page.items.single.username, 'alice');
      expect(page.total, 1);
      expect(page.hasMore, isFalse);
    });

    test('encode từ khoá có dấu và gửi kèm bộ lọc trạng thái', () async {
      when(() => api.get(any())).thenAnswer(
        (_) async => {'items': [], 'total': 0, 'offset': 0, 'hasMore': false},
      );

      await repo.listUsers(
        query: 'Nguyễn Văn',
        status: AdminUserStatusFilter.deactivated,
        limit: 10,
        offset: 20,
      );

      verify(
        () => api.get(
          '/api/users?status=DEACTIVATED&limit=10&offset=20'
          '&query=Nguy%E1%BB%85n+V%C4%83n',
        ),
      ).called(1);
    });

    test('đọc được role và trạng thái khoá của từng tài khoản', () async {
      when(() => api.get(any())).thenAnswer(
        (_) async => {
          'items': [
            userJson(id: 'u_admin', username: 'boss', role: 'ADMIN'),
            userJson(id: 'u_locked', username: 'bob', active: false),
          ],
          'total': 2,
          'offset': 0,
          'hasMore': true,
        },
      );

      final page = await repo.listUsers(status: AdminUserStatusFilter.all);

      expect(page.items.first.isAdmin, isTrue);
      expect(page.items.last.active, isFalse);
      expect(page.hasMore, isTrue);
    });
  });

  group('Thao tác ghi', () {
    test('updateRole gửi role dạng chuỗi backend hiểu', () async {
      when(
        () => api.put(any(), body: any(named: 'body')),
      ).thenAnswer((_) async => userJson(role: 'ADMIN'));

      final updated = await repo.updateRole('u_1', UserRole.admin);

      verify(
        () => api.put('/api/users/u_1/role', body: {'role': 'ADMIN'}),
      ).called(1);
      expect(updated.isAdmin, isTrue);
    });

    test('reactivateUser không kèm password thì gửi body rỗng', () async {
      when(
        () => api.post(any(), body: any(named: 'body')),
      ).thenAnswer((_) async => userJson());

      await repo.reactivateUser('u_1');

      verify(() => api.post('/api/users/u_1/reactivate', body: {})).called(1);
    });

    test('reactivateUser kèm password thì gửi kèm để đặt lại', () async {
      when(
        () => api.post(any(), body: any(named: 'body')),
      ).thenAnswer((_) async => userJson());

      await repo.reactivateUser('u_1', password: 'brandnew123');

      verify(
        () => api.post(
          '/api/users/u_1/reactivate',
          body: {'password': 'brandnew123'},
        ),
      ).called(1);
    });

    test('resetPassword trả mật khẩu tạm server sinh ra', () async {
      when(() => api.post(any())).thenAnswer(
        (_) async => {
          'userId': 'u_1',
          'username': 'alice',
          'temporaryPassword': 'Kt7m-2xQp-9RdW',
        },
      );

      final temporaryPassword = await repo.resetPassword('u_1');

      verify(() => api.post('/api/users/u_1/reset-password')).called(1);
      expect(temporaryPassword, 'Kt7m-2xQp-9RdW');
    });

    test('deactivateUser không chỉ định ai thì gửi body rỗng', () async {
      when(
        () => api.delete(any(), body: any(named: 'body')),
      ).thenAnswer((_) async => null);

      await repo.deactivateUser('u_1');

      // Body rỗng = "server tự chọn người kế nhiệm", giữ đúng hành vi cũ.
      verify(
        () => api.delete('/api/users/u_1', body: <String, dynamic>{}),
      ).called(1);
    });

    test('deactivateUser gửi kèm người kế nhiệm admin đã chỉ định', () async {
      when(
        () => api.delete(any(), body: any(named: 'body')),
      ).thenAnswer((_) async => null);

      await repo.deactivateUser(
        'u_1',
        successorByRoomId: {'c_room1': 'u_binh', 'c_room2': 'u_chi'},
      );

      verify(
        () => api.delete(
          '/api/users/u_1',
          body: {
            'successorByRoomId': {'c_room1': 'u_binh', 'c_room2': 'u_chi'},
          },
        ),
      ).called(1);
    });

    test('listOwnedRooms đọc nhóm kèm ứng viên và gợi ý mặc định', () async {
      when(() => api.get('/api/users/u_1/owned-rooms')).thenAnswer(
        (_) async => [
          {
            'roomId': 'c_room1',
            'name': 'Nhóm dự án',
            'memberCount': 3,
            'defaultSuccessorId': 'u_binh',
            'candidates': [
              {
                'userId': 'u_binh',
                'displayName': 'Bình',
                'username': 'binh',
                'isDeputy': true,
                'active': true,
              },
            ],
          },
        ],
      );

      final rooms = await repo.listOwnedRooms('u_1');

      expect(rooms, hasLength(1));
      expect(rooms.first.name, 'Nhóm dự án');
      expect(rooms.first.defaultSuccessorId, 'u_binh');
      expect(rooms.first.candidates.single.isDeputy, isTrue);
      expect(rooms.first.hasNoCandidate, isFalse);
    });

    test('listOwnedRooms — nhóm không còn ai thì hasNoCandidate', () async {
      when(() => api.get('/api/users/u_1/owned-rooms')).thenAnswer(
        (_) async => [
          {
            'roomId': 'c_alone',
            'name': 'Nhóm một mình',
            'memberCount': 1,
            'defaultSuccessorId': null,
            'candidates': <dynamic>[],
          },
        ],
      );

      final rooms = await repo.listOwnedRooms('u_1');

      expect(rooms.single.hasNoCandidate, isTrue);
      expect(rooms.single.defaultSuccessorId, isNull);
    });
  });
}
