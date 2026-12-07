import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/app_update.dart';

final appUpdateRepositoryProvider = Provider<AppUpdateRepository>((ref) {
  return AppUpdateRepository(ref.watch(apiClientProvider));
});

class AppUpdateRepository {
  static const String latestVersionPath = '/api/app/latest-version';

  final ApiClient _api;

  AppUpdateRepository(this._api);

  /// Hỏi backend xem bản đang chạy đã cũ chưa.
  ///
  /// Trả `null` khi nền tảng này chưa công bố bản phát hành nào (backend trả 204)
  /// — chưa có gì để so, không phải lỗi.
  Future<AppUpdateStatus?> fetchStatus({
    required String platform,
    required int currentVersionCode,
  }) async {
    final json = await _api.get(
      '$latestVersionPath'
      '?platform=$platform&currentVersionCode=$currentVersionCode',
    );
    if (json is! Map<String, dynamic>) return null;
    return AppUpdateStatus.fromJson(json);
  }
}
