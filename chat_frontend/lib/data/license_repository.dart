import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/license_status.dart';

final licenseRepositoryProvider = Provider<LicenseRepository>((ref) {
  return LicenseRepository(ref.watch(apiClientProvider));
});

/// Trạng thái bản quyền của máy chủ on-premise.
class LicenseRepository {
  final ApiClient _api;
  LicenseRepository(this._api);

  Future<LicenseStatus> status() async {
    final res = await _api.get('/api/license/status') as Map<String, dynamic>;
    return LicenseStatus.fromJson(res);
  }
}
