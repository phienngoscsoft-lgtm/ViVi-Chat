import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/user.dart';
import 'models/user_summary.dart';

final userRepositoryProvider = Provider<UserRepository>((ref) {
  return UserRepository(ref.watch(apiClientProvider));
});

class UserRepository {
  final ApiClient _api;
  UserRepository(this._api);

  /// Tìm user theo username/displayName. Backend áp dụng: prefix trên `username`,
  /// substring (case-insensitive) trên `displayName`; loại trừ caller; tối đa 20
  /// kết quả. Mọi ký tự đặc biệt LIKE (%, _, !) trong [q] được server escape literal.
  Future<List<UserSummary>> search(String q) async {
    final encoded = Uri.encodeQueryComponent(q);
    final res =
        await _api.get('/api/users/search?q=$encoded') as Map<String, dynamic>;
    return (res['items'] as List)
        .cast<Map<String, dynamic>>()
        .map(UserSummary.fromJson)
        .toList();
  }

  /// Hồ sơ đầy đủ của một user theo id (dùng cho dialog xem hồ sơ đối phương).
  Future<AppUser> fetchUserProfile(String userId) async {
    final res = await _api.get('/api/users/$userId') as Map<String, dynamic>;
    return AppUser.fromJson(res);
  }
}
