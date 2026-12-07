import 'package:chat_frontend/data/admin_user_repository.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/features/admin/admin_users_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAdminUserRepository extends Mock implements AdminUserRepository {}

AppUser _user(String username) =>
    AppUser(id: 'u_$username', username: username, displayName: username);

AdminUserPage _page(
  List<String> usernames, {
  required int total,
  required bool hasMore,
  int offset = 0,
}) => AdminUserPage(
  items: usernames.map(_user).toList(),
  total: total,
  offset: offset,
  hasMore: hasMore,
);

void main() {
  late _MockAdminUserRepository repo;
  late ProviderContainer container;

  setUpAll(() {
    registerFallbackValue(AdminUserStatusFilter.active);
  });

  setUp(() {
    repo = _MockAdminUserRepository();
    container = ProviderContainer(
      overrides: [adminUserRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
  });

  /// Đọc state sau khi provider tải xong trang đầu.
  ///
  /// Phải giữ một subscription: provider là autoDispose nên không có listener là
  /// notifier bị huỷ ngay sau `read`, kéo theo bộ lọc đang chọn bị quên sạch.
  Future<AdminUsersState> readState() async {
    container.listen(adminUsersControllerProvider, (_, _) {});
    return container.read(adminUsersControllerProvider.future);
  }

  group('Tải trang đầu', () {
    test('lấy 30 bản ghi đang hoạt động và giữ lại tổng số', () async {
      when(
        () => repo.listUsers(
          query: any(named: 'query'),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
          offset: any(named: 'offset'),
        ),
      ).thenAnswer((_) async => _page(['alice'], total: 42, hasMore: true));

      final state = await readState();

      expect(state.users.single.username, 'alice');
      expect(state.total, 42);
      expect(state.hasMore, isTrue);
      verify(
        () => repo.listUsers(
          query: '',
          status: AdminUserStatusFilter.active,
          limit: AdminUsersController.pageSize,
          offset: 0,
        ),
      ).called(1);
    });
  });

  group('loadMore', () {
    test('nối trang sau vào cuối danh sách, offset theo số đã tải', () async {
      when(
        () => repo.listUsers(
          query: any(named: 'query'),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
          offset: 0,
        ),
      ).thenAnswer((_) async => _page(['alice'], total: 2, hasMore: true));
      when(
        () => repo.listUsers(
          query: any(named: 'query'),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
          offset: 1,
        ),
      ).thenAnswer((_) async => _page(['bob'], total: 2, hasMore: false));

      await readState();
      await container.read(adminUsersControllerProvider.notifier).loadMore();

      final state = container.read(adminUsersControllerProvider).value!;
      expect(state.users.map((u) => u.username), ['alice', 'bob']);
      expect(state.hasMore, isFalse);
      expect(state.isLoadingMore, isFalse);
    });

    test('không gọi thêm request khi đã hết dữ liệu', () async {
      when(
        () => repo.listUsers(
          query: any(named: 'query'),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
          offset: any(named: 'offset'),
        ),
      ).thenAnswer((_) async => _page(['alice'], total: 1, hasMore: false));

      await readState();
      await container.read(adminUsersControllerProvider.notifier).loadMore();

      verify(
        () => repo.listUsers(
          query: any(named: 'query'),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
          offset: any(named: 'offset'),
        ),
      ).called(1);
    });
  });

  group('Tìm kiếm và lọc', () {
    test('search có debounce — gõ liên tục chỉ gọi server một lần', () async {
      when(
        () => repo.listUsers(
          query: any(named: 'query'),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
          offset: any(named: 'offset'),
        ),
      ).thenAnswer((_) async => _page(const [], total: 0, hasMore: false));

      await readState();
      final controller = container.read(adminUsersControllerProvider.notifier);
      controller.search('a');
      controller.search('al');
      controller.search('ali');

      await Future<void>.delayed(
        AdminUsersController.searchDebounce + const Duration(milliseconds: 50),
      );

      verify(
        () => repo.listUsers(
          query: 'ali',
          status: AdminUserStatusFilter.active,
          limit: AdminUsersController.pageSize,
          offset: 0,
        ),
      ).called(1);
    });

    test('đổi bộ lọc trạng thái tải lại ngay từ trang đầu', () async {
      when(
        () => repo.listUsers(
          query: any(named: 'query'),
          status: any(named: 'status'),
          limit: any(named: 'limit'),
          offset: any(named: 'offset'),
        ),
      ).thenAnswer((_) async => _page(['locked'], total: 1, hasMore: false));

      await readState();
      container
          .read(adminUsersControllerProvider.notifier)
          .filterByStatus(AdminUserStatusFilter.deactivated);
      // Không dùng `.future` được: refresh() đặt state thủ công chứ không rebuild
      // provider, nên future của lần build đầu đã hoàn thành từ trước.
      await pumpEventQueue();

      final state = container.read(adminUsersControllerProvider).value!;
      expect(state.status, AdminUserStatusFilter.deactivated);
      verify(
        () => repo.listUsers(
          query: '',
          status: AdminUserStatusFilter.deactivated,
          limit: AdminUsersController.pageSize,
          offset: 0,
        ),
      ).called(1);
    });
  });
}
