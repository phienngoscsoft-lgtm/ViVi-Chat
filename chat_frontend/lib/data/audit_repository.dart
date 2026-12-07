import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/audit_event.dart';

final auditRepositoryProvider = Provider<AuditRepository>((ref) {
  return AuditRepository(ref.watch(apiClientProvider));
});

/// Đọc nhật ký kiểm toán cho admin (feature 042, `GET /api/audit-events`).
class AuditRepository {
  AuditRepository(this._api);

  final ApiClient _api;

  /// Mới nhất trước. [action] null = mọi loại sự kiện.
  Future<AuditEventPage> listEvents({
    String? action,
    int limit = 50,
    int offset = 0,
  }) async {
    final params = <String, String>{
      'limit': '$limit',
      'offset': '$offset',
      'action': ?action,
    };
    final qs = params.entries
        .map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    final raw = await _api.get('/api/audit-events?$qs') as Map<String, dynamic>;
    return AuditEventPage.fromJson(raw);
  }
}
