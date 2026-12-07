import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/user_presence.dart';

final presenceRepositoryProvider = Provider<PresenceRepository>((ref) {
  return PresenceRepository(ref.watch(apiClientProvider));
});

/// Feature 036 — Nguồn chân lý cho trạng thái hoạt động.
class PresenceRepository {
  PresenceRepository(this._api);

  final ApiClient _api;

  /// Trần số id mỗi lần hỏi, khớp `app.presence.max-batch-size` phía backend.
  /// Vượt trần thì backend trả 400, nên chia lô ở đây thay vì để lỗi lọt ra.
  static const int maxUserIdsPerRequest = 200;

  Future<PresenceSnapshot> fetchPresence(List<String> userIds) async {
    if (userIds.isEmpty) {
      return PresenceSnapshot(
        presenceByUserId: const {},
        serverTime: DateTime.now().toUtc(),
      );
    }

    final merged = <String, UserPresence>{};
    DateTime? latestServerTime;

    for (var start = 0; start < userIds.length; start += maxUserIdsPerRequest) {
      final end = (start + maxUserIdsPerRequest).clamp(0, userIds.length);
      final batch = userIds.sublist(start, end);
      final snapshot = await _fetchOneBatch(batch);
      merged.addAll(snapshot.presenceByUserId);
      latestServerTime = snapshot.serverTime;
    }

    return PresenceSnapshot(
      presenceByUserId: merged,
      serverTime: latestServerTime ?? DateTime.now().toUtc(),
    );
  }

  Future<PresenceSnapshot> _fetchOneBatch(List<String> userIds) async {
    final res =
        await _api.get('/api/presence?userIds=${userIds.join(',')}')
            as Map<String, dynamic>;

    final items = (res['items'] as List<dynamic>? ?? const []);
    final presenceByUserId = <String, UserPresence>{};
    for (final item in items) {
      final json = item as Map<String, dynamic>;
      final userId = json['userId'] as String?;
      if (userId == null) continue;
      presenceByUserId[userId] = UserPresence.fromJson(json);
    }

    final rawServerTime = res['serverTime'] as String?;
    return PresenceSnapshot(
      presenceByUserId: presenceByUserId,
      serverTime:
          (rawServerTime == null ? null : DateTime.tryParse(rawServerTime))
              ?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }
}
