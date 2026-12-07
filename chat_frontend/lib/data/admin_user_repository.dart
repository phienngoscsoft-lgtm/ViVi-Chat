import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/user.dart';
import '../core/l10n/current_l10n.dart';

final adminUserRepositoryProvider = Provider<AdminUserRepository>((ref) {
  return AdminUserRepository(ref.watch(apiClientProvider));
});

/// Bộ lọc trạng thái tài khoản của màn quản trị. Khớp enum `UserListStatus` ở backend.
enum AdminUserStatusFilter {
  active('ACTIVE'),
  deactivated('DEACTIVATED'),
  all('ALL');

  const AdminUserStatusFilter(this.wireValue);

  final String wireValue;

  String get label => switch (this) {
    active => currentL10n().active,
    deactivated => currentL10n().adminFilterLocked,
    all => currentL10n().all,
  };
}

/// Một nhóm mà người sắp bị khoá đang làm trưởng, kèm những người có thể nhận quyền.
///
/// Admin xem danh sách này TRƯỚC khi khoá để chỉ định người thay. Không chỉ định thì
/// server tự chọn [defaultSuccessorId].
class OwnedRoom {
  const OwnedRoom({
    required this.roomId,
    required this.name,
    required this.memberCount,
    required this.defaultSuccessorId,
    required this.candidates,
  });

  final String roomId;
  final String name;
  final int memberCount;

  /// `null` khi nhóm không còn ai ngoài trưởng nhóm — lúc đó không chuyển được cho ai
  /// và nhóm giữ nguyên trưởng cũ.
  final String? defaultSuccessorId;

  final List<SuccessorCandidate> candidates;

  bool get hasNoCandidate => candidates.isEmpty;

  factory OwnedRoom.fromJson(Map<String, dynamic> json) => OwnedRoom(
    roomId: json['roomId'] as String,
    name: (json['name'] as String?) ?? '',
    memberCount: (json['memberCount'] as num?)?.toInt() ?? 0,
    defaultSuccessorId: json['defaultSuccessorId'] as String?,
    candidates: ((json['candidates'] as List?) ?? const [])
        .map((e) => SuccessorCandidate.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

/// Một người có thể nhận quyền trưởng nhóm.
class SuccessorCandidate {
  const SuccessorCandidate({
    required this.userId,
    required this.displayName,
    required this.username,
    required this.isDeputy,
    required this.active,
  });

  final String userId;
  final String displayName;
  final String username;

  /// Đang là phó nhóm — nhóm được luật tự động ưu tiên trước.
  final bool isDeputy;

  /// `false` = tài khoản này cũng đang bị khoá; chọn vào thì nhóm kẹt tiếp.
  final bool active;

  factory SuccessorCandidate.fromJson(Map<String, dynamic> json) =>
      SuccessorCandidate(
        userId: json['userId'] as String,
        displayName: (json['displayName'] as String?) ?? '',
        username: (json['username'] as String?) ?? '',
        isDeputy: json['isDeputy'] as bool? ?? false,
        active: json['active'] as bool? ?? true,
      );
}

/// Một trang kết quả của `GET /api/users`.
class AdminUserPage {
  final List<AppUser> items;
  final int total;
  final int offset;
  final bool hasMore;

  const AdminUserPage({
    required this.items,
    required this.total,
    required this.offset,
    required this.hasMore,
  });

  factory AdminUserPage.fromJson(Map<String, dynamic> json) => AdminUserPage(
    items: (json['items'] as List<dynamic>)
        .map((j) => AppUser.fromJson(j as Map<String, dynamic>))
        .toList(),
    total: (json['total'] as num).toInt(),
    offset: (json['offset'] as num).toInt(),
    hasMore: json['hasMore'] as bool? ?? false,
  );
}

/// Wrapper cho các REST endpoint quản trị nhân sự (`/api/users`) chỉ dùng ở màn
/// admin: liệt kê, tạo, cập nhật, phân quyền, khoá và mở khoá tài khoản. Tách khỏi
/// [UserRepository] (chỉ phục vụ tra cứu/tìm kiếm cho người dùng thường).
class AdminUserRepository {
  final ApiClient _api;
  AdminUserRepository(this._api);

  /// Một trang nhân sự. Tìm kiếm và lọc đều do server làm — danh sách có thể rất
  /// dài nên client không tải hết về rồi lọc tại chỗ.
  Future<AdminUserPage> listUsers({
    String query = '',
    AdminUserStatusFilter status = AdminUserStatusFilter.active,
    int limit = 30,
    int offset = 0,
  }) async {
    final params = <String, String>{
      'status': status.wireValue,
      'limit': '$limit',
      'offset': '$offset',
      if (query.trim().isNotEmpty) 'query': query.trim(),
    };
    final qs = params.entries
        .map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    final raw = await _api.get('/api/users?$qs') as Map<String, dynamic>;
    return AdminUserPage.fromJson(raw);
  }

  /// Tạo tài khoản nhân viên mới.
  Future<void> createUser({
    required String username,
    required String password,
    required String displayName,
  }) async {
    await _api.post(
      '/api/users',
      body: {
        'username': username,
        'password': password,
        'displayName': displayName,
      },
    );
  }

  /// Cập nhật hồ sơ nhân viên. [password] null = giữ nguyên mật khẩu hiện tại.
  Future<void> updateUser(
    String userId, {
    required String displayName,
    String? department,
    String? jobTitle,
    String? workEmail,
    String? password,
  }) async {
    await _api.put(
      '/api/users/$userId',
      body: {
        'displayName': displayName,
        'department': department,
        'jobTitle': jobTitle,
        'workEmail': workEmail,
        'password': password,
      },
    );
  }

  /// Cấp hoặc thu quyền quản trị.
  Future<AppUser> updateRole(String userId, UserRole role) async {
    final raw = await _api.put(
      '/api/users/$userId/role',
      body: {'role': role.toJson()},
    );
    return AppUser.fromJson(raw as Map<String, dynamic>);
  }

  /// Đặt lại mật khẩu hộ nhân viên quên mật khẩu.
  ///
  /// Trả về mật khẩu tạm — server chỉ lưu hash nên đây là lần DUY NHẤT đọc được
  /// chuỗi này; gọi lại sẽ sinh mật khẩu khác. Người dùng buộc phải đổi ở lần
  /// đăng nhập kế tiếp.
  Future<String> resetPassword(String userId) async {
    final raw =
        await _api.post('/api/users/$userId/reset-password')
            as Map<String, dynamic>;
    return raw['temporaryPassword'] as String;
  }

  /// Các nhóm người này đang làm trưởng — hỏi trước khi khoá để admin chỉ định
  /// người thay. Danh sách rỗng nghĩa là khoá không ảnh hưởng nhóm nào.
  Future<List<OwnedRoom>> listOwnedRooms(String userId) async {
    final raw = await _api.get('/api/users/$userId/owned-rooms') as List;
    return raw
        .map((e) => OwnedRoom.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Khoá tài khoản. Đảo ngược được bằng [reactivateUser].
  ///
  /// [successorByRoomId] (roomId → userId) là người admin chỉ định nhận quyền trưởng
  /// nhóm. Nhóm không có trong map thì server tự chọn theo luật mặc định.
  Future<void> deactivateUser(
    String userId, {
    Map<String, String> successorByRoomId = const {},
  }) async {
    await _api.delete(
      '/api/users/$userId',
      body: {
        if (successorByRoomId.isNotEmpty)
          'successorByRoomId': successorByRoomId,
      },
    );
  }

  /// Mở khoá tài khoản. [password] khác null thì đặt lại mật khẩu luôn — bắt buộc
  /// với tài khoản bị khoá theo cách cũ (mật khẩu khi đó đã bị ghi đè).
  Future<AppUser> reactivateUser(String userId, {String? password}) async {
    final raw = await _api.post(
      '/api/users/$userId/reactivate',
      body: {if (password != null && password.isNotEmpty) 'password': password},
    );
    return AppUser.fromJson(raw as Map<String, dynamic>);
  }
}
