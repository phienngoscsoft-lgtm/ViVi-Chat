import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/user_tag.dart';

final tagRepositoryProvider = Provider<TagRepository>((ref) {
  return TagRepository(ref.watch(apiClientProvider));
});

/// Feature 028 — thẻ phân loại hội thoại của người dùng hiện tại.
///
/// Backend tự seed 6 thẻ mặc định ở lần gọi [list] đầu tiên, nên client không
/// cần biết bộ mặc định là gì.
class TagRepository {
  final ApiClient _api;
  TagRepository(this._api);

  Future<List<UserTag>> list() async {
    final res = await _api.get('/api/tags') as Map<String, dynamic>;
    return _parseList(res);
  }

  Future<UserTag> create({
    required String name,
    required String colorHex,
    List<String> conversationIds = const [],
  }) async {
    final res =
        await _api.post(
              '/api/tags',
              body: {
                'name': name,
                'color': colorHex,
                'conversationIds': conversationIds,
              },
            )
            as Map<String, dynamic>;
    return UserTag.fromJson(res);
  }

  Future<UserTag> update({
    required String tagId,
    required String name,
    required String colorHex,
  }) async {
    final res =
        await _api.put(
              '/api/tags/$tagId',
              body: {'name': name, 'color': colorHex},
            )
            as Map<String, dynamic>;
    return UserTag.fromJson(res);
  }

  /// Xoá thẻ; trả về số hội thoại bị gỡ phân loại theo.
  Future<int> delete(String tagId) async {
    final res = await _api.delete('/api/tags/$tagId') as Map<String, dynamic>;
    return (res['unassignedConversations'] as num?)?.toInt() ?? 0;
  }

  /// Thứ tự mới phải chứa trọn bộ thẻ — backend từ chối danh sách thiếu.
  Future<List<UserTag>> reorder(List<String> tagIds) async {
    final res =
        await _api.put('/api/tags/order', body: {'tagIds': tagIds})
            as Map<String, dynamic>;
    return _parseList(res);
  }

  /// Đặt lại trọn bộ hội thoại mang thẻ này; hội thoại ngoài danh sách bị gỡ thẻ.
  Future<void> setConversations(String tagId, List<String> conversationIds) {
    return _api.put(
      '/api/tags/$tagId/conversations',
      body: {'conversationIds': conversationIds},
    );
  }

  List<UserTag> _parseList(Map<String, dynamic> res) {
    final items = (res['items'] as List<dynamic>? ?? const []);
    return items
        .cast<Map<String, dynamic>>()
        .map(UserTag.fromJson)
        .toList(growable: false);
  }
}
