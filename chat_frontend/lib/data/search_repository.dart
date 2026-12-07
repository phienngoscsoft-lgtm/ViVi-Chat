import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/message_search_filter.dart';
import 'models/search_result.dart';

/// Phạm vi search — tương ứng các tab Zalo-style trên UI.
///
/// - [all] (tab "Tất cả"): trả contacts + messages với preview limit nhỏ.
/// - [contacts] (tab "Liên hệ"): chỉ contacts, limit lớn hơn.
/// - [messages] (tab "Tin nhắn"): chỉ messages, limit lớn hơn.
enum SearchScope {
  all,
  contacts,
  messages,
  files;

  String get apiValue => name;
}

final searchRepositoryProvider = Provider<SearchRepository>((ref) {
  return SearchRepository(ref.watch(apiClientProvider));
});

class SearchRepository {
  final ApiClient _api;
  SearchRepository(this._api);

  /// Global search: trộn contacts + messages theo scope. Trả [SearchResult.empty]
  /// khi query trống (không bắn HTTP) — vừa tiết kiệm round-trip, vừa cho UI
  /// reset state nhanh khi user bấm clear.
  ///
  /// [filter] chỉ có hiệu lực khi `scope = messages` (server ignore nếu khác).
  /// Khi field nào trong filter là `null` → param tương ứng KHÔNG xuất hiện
  /// trong query string → server áp default (không lọc).
  Future<SearchResult> search(
    String q, {
    SearchScope scope = SearchScope.all,
    MessageSearchFilter filter = MessageSearchFilter.empty,
  }) async {
    final trimmed = q.trim();
    if (trimmed.isEmpty) return SearchResult.empty;

    final params = <String, String>{'q': trimmed, 'scope': scope.apiValue};
    if (filter.senderId != null) params['senderId'] = filter.senderId!;
    if (filter.from != null) {
      params['from'] = filter.from!.millisecondsSinceEpoch.toString();
    }
    if (filter.to != null) {
      params['to'] = filter.to!.millisecondsSinceEpoch.toString();
    }
    final qs = params.entries
        .map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');

    final res = await _api.get('/api/search?$qs') as Map<String, dynamic>;
    return SearchResult.fromJson(res);
  }
}
