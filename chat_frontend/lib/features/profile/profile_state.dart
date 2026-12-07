import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api_client.dart';
import '../../data/models/user.dart';
import '../../services/auth_storage.dart';
import '../../services/local_cache_service.dart';

/// Feature 015 — State của trang Hồ sơ.
///
/// `meProvider` fetch `GET /api/me`. Khi user upload/xoá avatar, gọi
/// `ref.invalidate(meProvider)` để refetch — UI tự rerender với avatar mới.
final meProvider = AsyncNotifierProvider.autoDispose<MeNotifier, AppUser>(() {
  return MeNotifier();
});

/// Quyền admin hệ thống — đọc từ `role` mà backend trả về (cột `users.role`).
///
/// Là nguồn chân lý duy nhất cho "user hiện tại có phải admin không" để nav rail
/// và shell không tự suy quyền rải rác. Trả `false` khi chưa có `me` (đang tải /
/// lỗi / vừa đăng xuất) — mặc định an toàn: không lộ chức năng admin.
///
/// Đây chỉ là lớp hiển thị: backend vẫn kiểm tra quyền trên từng request, nên
/// client cũ hay client bị sửa cũng không gọi được endpoint quản trị.
final isAdminProvider = Provider.autoDispose<bool>((ref) {
  return ref.watch(meProvider).valueOrNull?.isAdmin ?? false;
});

/// Mật khẩu hiện tại do admin đặt hộ — người dùng phải tự đổi trước khi dùng app.
///
/// Nguồn chân lý duy nhất cho trạng thái "tài khoản đang bị khoá chờ đổi mật
/// khẩu": màn chặn dựa vào nó để che giao diện, và tầng app dựa vào nó để KHÔNG
/// khởi động dịch vụ theo phiên (realtime, danh sách hội thoại, hàng đợi gửi).
/// Backend từ chối mọi API của họ bằng 403 `PASSWORD_CHANGE_REQUIRED`; dịch vụ
/// nào lỡ chạy lúc đó sẽ giữ nguyên lỗi ấy cả sau khi người dùng đã đổi xong.
final passwordChangeRequiredProvider = Provider.autoDispose<bool>((ref) {
  return ref.watch(meProvider).valueOrNull?.mustChangePassword ?? false;
});

/// Được chạy các dịch vụ theo phiên (realtime, danh sách hội thoại, hàng đợi
/// gửi…): đã đăng nhập và không bị khoá chờ đổi mật khẩu.
///
/// Hồ sơ chưa nạp xong thì coi như không khoá — chặn lúc chưa biết là nhốt cả
/// người dùng offline ngoài app. Khe hở đó đã được `AuthRepository` lấp bằng
/// cách gieo hồ sơ vào cache ngay khi đăng nhập.
final sessionServicesAllowedProvider = Provider.autoDispose<bool>((ref) {
  // Chưa đăng nhập thì không hỏi cờ — hỏi là dựng meProvider, tức gọi `/api/me`.
  if (ref.watch(myUserIdProvider).valueOrNull == null) return false;
  return !ref.watch(passwordChangeRequiredProvider);
});

class MeNotifier extends AutoDisposeAsyncNotifier<AppUser> {
  /// Tài khoản mà hồ sơ trong instance này thuộc về, chụp lúc [build].
  String? _ownerAccountId;
  AuthStorage? _authStorage;

  @override
  FutureOr<AppUser> build() {
    // Dựng lại khi đổi người dùng. Provider này là autoDispose nên thường đã tự
    // huỷ lúc về màn đăng nhập, nhưng phụ thuộc tường minh mới là thứ bảo đảm:
    // hồ sơ ở đây chính là tên + avatar hiện trên thanh điều hướng, sai một
    // frame cũng là lộ thông tin của tài khoản trước.
    _ownerAccountId = ref.watch(currentAccountIdProvider);
    _authStorage = ref.read(authStorageProvider);

    final cache = ref.watch(localCacheServiceProvider);
    final cached = cache.getMeSync();
    _fetchFresh();
    if (cached != null) {
      return cached;
    }
    return _fetchDirect();
  }

  Future<AppUser> _fetchDirect() async {
    final api = ref.read(apiClientProvider);
    final json = await api.get('/api/me');
    final user = AppUser.fromJson(json as Map<String, dynamic>);
    // Lời gọi này có thể đã bay từ trước lúc đăng xuất và chỉ về sau khi
    // `AuthRepository` dọn cache — ghi tiếp là gieo hồ sơ của chủ cũ vào cache
    // của chủ mới, để lần đăng nhập sau `getMeSync()` trả nhầm người.
    if (_ownerAccountId != null &&
        _ownerAccountId == _authStorage?.currentUserId) {
      final cache = ref.read(localCacheServiceProvider);
      await cache.saveMe(user);
    }
    return user;
  }

  Future<void> _fetchFresh() async {
    try {
      final user = await _fetchDirect();
      state = AsyncValue.data(user);
    } catch (e, stack) {
      if (!state.hasValue) {
        state = AsyncValue.error(e, stack);
      }
    }
  }
}

/// Cập nhật thông tin cá nhân.
final updateProfileProvider = Provider((ref) {
  final api = ref.watch(apiClientProvider);
  return ({
    required String displayName,
    String? department,
    String? jobTitle,
    String? workEmail,
  }) async {
    final res = await api.put(
      '/api/users/profile',
      body: {
        'displayName': displayName,
        'department': department,
        'jobTitle': jobTitle,
        'workEmail': workEmail,
      },
    );
    ref.invalidate(meProvider);
    return AppUser.fromJson(res as Map<String, dynamic>);
  };
});
