import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/env.dart';
import 'api_client.dart';

final userDataRepositoryProvider = Provider<UserDataRepository>((ref) {
  return UserDataRepository(ref.watch(apiClientProvider));
});

/// Link tải bản xuất dữ liệu (feature 045) — sống vài phút, không cần token đăng nhập.
class UserDataExportLink {
  const UserDataExportLink({required this.url, required this.fileName});

  final String url;
  final String fileName;
}

/// Xuất / xoá dữ liệu người dùng (feature 045, chỉ admin).
class UserDataRepository {
  UserDataRepository(this._api);

  final ApiClient _api;

  Future<UserDataExportLink> requestExport(String userId) async {
    final raw =
        await _api.post('/api/users/$userId/data-export')
            as Map<String, dynamic>;
    return UserDataExportLink(
      url: '${Env.apiBaseUrl}${raw['downloadPath'] as String}',
      fileName: raw['fileName'] as String,
    );
  }

  /// @return số tin nhắn đã xoá (0 khi giữ tin).
  Future<int> erase(String userId, {required bool deleteSentMessages}) async {
    final raw =
        await _api.post(
              '/api/users/$userId/erase',
              body: {'deleteSentMessages': deleteSentMessages},
            )
            as Map<String, dynamic>;
    return (raw['deletedMessages'] as num?)?.toInt() ?? 0;
  }
}
