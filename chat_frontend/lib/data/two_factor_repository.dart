import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/two_factor.dart';

final twoFactorRepositoryProvider = Provider<TwoFactorRepository>((ref) {
  return TwoFactorRepository(ref.watch(apiClientProvider));
});

/// Trạng thái 2FA của tài khoản đang đăng nhập; invalidate sau khi bật/tắt.
final twoFactorStatusProvider = FutureProvider.autoDispose<TwoFactorStatus>((
  ref,
) {
  return ref.watch(twoFactorRepositoryProvider).status();
});

/// API xác thực 2 lớp (feature 043).
class TwoFactorRepository {
  TwoFactorRepository(this._api);

  final ApiClient _api;

  Future<TwoFactorStatus> status() async {
    final raw = await _api.get('/api/me/two-factor') as Map<String, dynamic>;
    return TwoFactorStatus.fromJson(raw);
  }

  Future<TwoFactorSetup> beginSetup() async {
    final raw =
        await _api.post('/api/me/two-factor/setup') as Map<String, dynamic>;
    return TwoFactorSetup.fromJson(raw);
  }

  /// Bật 2FA bằng mã đầu tiên; trả mã dự phòng (chỉ thấy được lần này). Sau đó
  /// làm mới phiên để token không còn mang cờ "buộc thiết lập".
  Future<List<String>> enable(String code) async {
    final raw =
        await _api.post('/api/me/two-factor/enable', body: {'code': code})
            as Map<String, dynamic>;
    await _api.refreshSession();
    return ((raw['recoveryCodes'] as List?) ?? const []).cast<String>();
  }

  Future<void> disable(String code) async {
    await _api.post('/api/me/two-factor/disable', body: {'code': code});
  }

  /// Admin gỡ 2FA cho người mất điện thoại.
  Future<void> resetForUser(String userId) async {
    await _api.delete('/api/users/$userId/two-factor');
  }
}
