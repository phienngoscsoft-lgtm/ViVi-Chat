import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/admin_user_repository.dart';
import '../../data/models/user.dart';

/// Trạng thái danh sách nhân sự của màn quản trị.
///
/// [users] là những trang đã tải nối lại; [hasMore] cho biết còn trang sau để
/// cuộn tiếp. [total] là tổng số bản ghi khớp bộ lọc ở server, không phải số đã tải.
class AdminUsersState {
  final List<AppUser> users;
  final int total;
  final bool hasMore;
  final bool isLoadingMore;
  final String query;
  final AdminUserStatusFilter status;

  const AdminUsersState({
    this.users = const [],
    this.total = 0,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.query = '',
    this.status = AdminUserStatusFilter.active,
  });

  AdminUsersState copyWith({
    List<AppUser>? users,
    int? total,
    bool? hasMore,
    bool? isLoadingMore,
    String? query,
    AdminUserStatusFilter? status,
  }) => AdminUsersState(
    users: users ?? this.users,
    total: total ?? this.total,
    hasMore: hasMore ?? this.hasMore,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    query: query ?? this.query,
    status: status ?? this.status,
  );
}

final adminUsersControllerProvider =
    AsyncNotifierProvider.autoDispose<AdminUsersController, AdminUsersState>(
      AdminUsersController.new,
    );

/// Nguồn dữ liệu duy nhất cho màn quản lý nhân viên: giữ bộ lọc hiện hành, tải
/// từng trang và ghép lại. Mọi thao tác ghi (tạo/sửa/khoá/mở khoá/phân quyền) đều
/// kết thúc bằng [refresh] để danh sách khớp lại với server thay vì đoán tại chỗ.
class AdminUsersController extends AutoDisposeAsyncNotifier<AdminUsersState> {
  static const int pageSize = 30;

  /// Chờ người dùng ngừng gõ trước khi hỏi server — tránh mỗi phím một request.
  static const Duration searchDebounce = Duration(milliseconds: 300);

  Timer? _debounce;
  String _query = '';
  AdminUserStatusFilter _status = AdminUserStatusFilter.active;

  @override
  Future<AdminUsersState> build() async {
    ref.onDispose(() => _debounce?.cancel());
    return _fetchFirstPage();
  }

  Future<AdminUsersState> _fetchFirstPage() async {
    final page = await ref
        .read(adminUserRepositoryProvider)
        .listUsers(query: _query, status: _status, limit: pageSize, offset: 0);
    return AdminUsersState(
      users: page.items,
      total: page.total,
      hasMore: page.hasMore,
      query: _query,
      status: _status,
    );
  }

  /// Đổi từ khoá tìm kiếm. Có debounce nên gọi được trên từng ký tự.
  void search(String query) {
    _query = query;
    _debounce?.cancel();
    _debounce = Timer(searchDebounce, refresh);
  }

  /// Đổi bộ lọc trạng thái — áp dụng ngay, không debounce.
  void filterByStatus(AdminUserStatusFilter status) {
    if (status == _status) return;
    _status = status;
    _debounce?.cancel();
    refresh();
  }

  /// Tải lại từ trang đầu với bộ lọc hiện hành.
  Future<void> refresh() async {
    state = const AsyncValue<AdminUsersState>.loading().copyWithPrevious(state);
    state = await AsyncValue.guard(_fetchFirstPage);
  }

  /// Nối thêm trang kế tiếp. Bỏ qua nếu đang tải hoặc đã hết dữ liệu.
  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.isLoadingMore) return;

    state = AsyncValue.data(current.copyWith(isLoadingMore: true));
    try {
      final page = await ref
          .read(adminUserRepositoryProvider)
          .listUsers(
            query: current.query,
            status: current.status,
            limit: pageSize,
            offset: current.users.length,
          );
      state = AsyncValue.data(
        current.copyWith(
          users: [...current.users, ...page.items],
          total: page.total,
          hasMore: page.hasMore,
          isLoadingMore: false,
        ),
      );
    } catch (e, st) {
      // Giữ nguyên những trang đã tải: lỗi ở trang sau không nên xoá sạch màn hình.
      state = AsyncValue.data(current.copyWith(isLoadingMore: false));
      Error.throwWithStackTrace(e, st);
    }
  }
}
