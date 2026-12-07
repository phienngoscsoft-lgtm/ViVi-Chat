import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';

final centrifugoRepositoryProvider = Provider<CentrifugoRepository>((ref) {
  return CentrifugoRepository(ref.watch(apiClientProvider));
});

/// Cấp token kết nối/subscribe Centrifugo. Token do backend ký (HMAC) — client
/// chỉ lấy về rồi đưa cho SDK Centrifugo.
class CentrifugoRepository {
  final ApiClient _api;
  CentrifugoRepository(this._api);

  Future<Map<String, dynamic>> connectToken() async {
    return await _api.get('/api/centrifugo/token') as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> subscribeToken(String channel) async {
    return await _api.get(
          '/api/centrifugo/subscribe-token?channel=${Uri.encodeComponent(channel)}',
        )
        as Map<String, dynamic>;
  }
}
