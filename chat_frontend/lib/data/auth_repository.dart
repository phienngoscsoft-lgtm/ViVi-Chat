import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/auth_storage.dart';
import '../services/local_cache_service.dart';
import '../services/notification_service.dart';
import '../services/push_notification_manager.dart';
import 'api_client.dart';
import 'outbox/outbox_store.dart';
import 'models/user.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    ref.watch(apiClientProvider),
    ref.watch(authStorageProvider),
    ref,
  );
});

class AuthResult {
  final String token;
  final int expiresIn;
  final AppUser user;
  AuthResult({
    required this.token,
    required this.expiresIn,
    required this.user,
  });
}

/// Đúng mật khẩu nhưng tài khoản bật xác thực 2 lớp (feature 043): phải gửi mã
/// kèm [challengeToken] qua [AuthRepository.completeTwoFactorLogin].
class TwoFactorRequiredException implements Exception {
  TwoFactorRequiredException(this.challengeToken);

  final String challengeToken;
}

class AuthRepository {
  /// Trần cho bước bỏ hàng đợi khi đăng xuất. Trên web, một tab khác của app còn
  /// giữ kết nối tới cùng database thì trình duyệt chặn lệnh xoá cho tới khi tab đó
  /// đóng — đăng xuất không được phép treo theo nó.
  static const _outboxCleanupTimeout = Duration(seconds: 2);

  final ApiClient _api;
  final AuthStorage _storage;
  final Ref _ref;
  AuthRepository(this._api, this._storage, this._ref);

  Future<AuthResult> login(String username, String password) async {
    final res =
        await _api.post(
              '/api/auth/login',
              auth: false,
              body: {'username': username, 'password': password},
            )
            as Map<String, dynamic>;
    if (res['twoFactorRequired'] == true) {
      throw TwoFactorRequiredException(res['challengeToken'] as String);
    }
    return _persist(res);
  }

  /// Bước 2 đăng nhập: mã 6 số từ app Authenticator hoặc một mã dự phòng.
  Future<AuthResult> completeTwoFactorLogin(
    String challengeToken,
    String code,
  ) async {
    final res =
        await _api.post(
              '/api/auth/login/two-factor',
              auth: false,
              body: {'challengeToken': challengeToken, 'code': code},
            )
            as Map<String, dynamic>;
    return _persist(res);
  }

  Future<AuthResult> register(
    String username,
    String password,
    String displayName,
  ) async {
    final res =
        await _api.post(
              '/api/auth/register',
              auth: false,
              body: {
                'username': username,
                'password': password,
                'displayName': displayName,
              },
            )
            as Map<String, dynamic>;
    return _persist(res);
  }

  Future<void> logout() async {
    try {
      await _ref
          .read(pushNotificationManagerProvider)
          .unregisterToken()
          .timeout(const Duration(seconds: 1));
    } catch (_) {
      // Ignore Firebase/timeout errors on logout
    }

    try {
      final refreshToken = await _storage.readRefreshToken();
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _api
            .post(
              '/api/auth/logout',
              auth: false,
              body: {'refreshToken': refreshToken},
            )
            .timeout(const Duration(seconds: 1));
      }
    } catch (_) {
      // Ignored if API is down, token is invalid, or request timed out
    } finally {
      // Feature 033 (FR-005) — bỏ tin chờ gửi của tài khoản này TRƯỚC khi xoá
      // user_id, nếu không sẽ không còn biết hàng đợi nào là của ai.
      try {
        final userId = await _storage.readUserId();
        if (userId != null && userId.isNotEmpty) {
          await _ref
              .read(outboxStorageProvider)
              .deleteAccount(userId)
              .timeout(_outboxCleanupTimeout);
        }
      } catch (_) {}
      try {
        await _storage.clear();
      } catch (_) {}
      try {
        await _ref.read(localCacheServiceProvider).clearAll();
      } catch (_) {}
      // Thông báo đang nằm trên màn khoá mang nội dung tin nhắn của tài khoản
      // vừa rời máy — nhất là khi bị máy chủ đá ra vì đổi mật khẩu hay bị khoá.
      try {
        await _ref.read(notificationServiceProvider).cancelAllNotifications();
      } catch (_) {}
    }
  }

  /// Đổi mật khẩu — máy chủ đăng xuất mọi thiết bị khác, còn máy này nhận phiên
  /// mới ngay trong phản hồi.
  ///
  /// Máy chủ cũng gỡ mọi máy nhận push của tài khoản, kể cả máy này; [_persist]
  /// đăng ký lại token nên máy vẫn tiếp tục nhận thông báo.
  Future<AuthResult> changePassword(String oldPassword, String newPassword) {
    return _api.rotateCredentials(() async {
      final res =
          await _api.put(
                '/api/auth/change-password',
                auth: true,
                body: {'oldPassword': oldPassword, 'newPassword': newPassword},
              )
              as Map<String, dynamic>;
      return _persist(res);
    });
  }

  Future<AuthResult> _persist(Map<String, dynamic> json) async {
    final cache = _ref.read(localCacheServiceProvider);
    // Dọn dẹp local cache của tài khoản cũ trước khi lưu session của tài khoản mới
    try {
      await cache.clearAll();
    } catch (_) {
      // Bỏ qua lỗi dọn dẹp cache
    }

    final user = AppUser.fromJson(json['user'] as Map<String, dynamic>);
    // Gieo sẵn hồ sơ TRƯỚC khi lưu phiên (lưu phiên mới làm app dựng lại): khung
    // hình đầu tiên đã biết cờ mustChangePassword. Thiếu nó, app chạy thử vài
    // trăm ms chờ `/api/me` — đủ để danh sách hội thoại và realtime ăn 403
    // PASSWORD_CHANGE_REQUIRED rồi giữ lỗi đó cả sau khi đã đổi mật khẩu.
    try {
      await cache.saveMe(user);
    } catch (_) {
      // Thiếu cache chỉ mất lợi thế biết sớm — hồ sơ vẫn được nạp từ `/api/me`.
    }
    final token = json['token'] as String;
    final expiresIn = (json['expiresIn'] as num).toInt();
    final refreshToken = json['refreshToken'] as String?;
    await _storage.save(
      token: token,
      userId: user.id,
      username: user.username,
      refreshToken: refreshToken,
    );

    try {
      _ref.read(pushNotificationManagerProvider).registerToken();
    } catch (_) {
      // Ignore Firebase errors on persist
    }

    return AuthResult(token: token, expiresIn: expiresIn, user: user);
  }
}
