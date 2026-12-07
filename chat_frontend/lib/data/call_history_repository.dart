import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/call_history.dart';

final callHistoryRepositoryProvider = Provider<CallHistoryRepository>((ref) {
  return CallHistoryRepository(ref.watch(apiClientProvider));
});

/// Lịch sử cuộc gọi gom từ mọi hội thoại (feature 046, tab "Cuộc gọi").
class CallHistoryRepository {
  CallHistoryRepository(this._api);

  final ApiClient _api;

  /// Mới nhất trước. Trang sau truyền [cursor] = `nextCursor` của trang trước.
  Future<CallHistoryPage> listCalls({String? cursor, int limit = 30}) async {
    final params = <String, String>{'limit': '$limit', 'cursor': ?cursor};
    final qs = params.entries
        .map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    final raw =
        await _api.get('/api/calls/history?$qs') as Map<String, dynamic>;
    return CallHistoryPage.fromJson(raw);
  }
}
