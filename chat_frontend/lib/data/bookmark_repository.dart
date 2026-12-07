import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import '../services/local_cache_service.dart';
import 'models/bookmark_entry.dart';

final bookmarkRepositoryProvider = Provider<BookmarkRepository>((ref) {
  return BookmarkRepository(
    ref.watch(apiClientProvider),
    ref.watch(localCacheServiceProvider),
  );
});

/// Feature 003 US5 — "Tin nhắn quan trọng": đánh dấu/bỏ đánh dấu tin nhắn (cá
/// nhân) và liệt kê danh sách bookmark (offline-first cho trang đầu).
class BookmarkRepository {
  final ApiClient _api;
  final LocalCacheService _localDb;
  BookmarkRepository(this._api, this._localDb);

  /// Đánh dấu / bỏ đánh dấu tin nhắn ("Tin nhắn quan trọng", US5).
  /// Cá nhân — peer không thấy. Idempotent server-side: PUT true 2 lần OK.
  /// Vượt limit (1000) → throw exception 409 BOOKMARK_LIMIT_REACHED.
  Future<BookmarkState> setBookmark(String messageId, bool bookmarked) async {
    final res =
        await _api.put(
              '/api/chat/messages/$messageId/bookmark',
              body: {'bookmarked': bookmarked},
            )
            as Map<String, dynamic>;
    return BookmarkState(
      messageId: res['messageId'] as String,
      bookmarked: res['bookmarked'] as bool,
      bookmarkedAt: (res['bookmarkedAt'] as num?)?.toInt(),
    );
  }

  /// List bookmark cá nhân ("Tin nhắn quan trọng" — US5).
  /// Cursor pagination: `before` = bookmarkedAt ms; null = trang đầu.
  Future<BookmarkListPage> listBookmarks({int? limit, int? before}) async {
    final qs = <String, String>{};
    if (limit != null) qs['limit'] = '$limit';
    if (before != null) qs['before'] = '$before';
    final path = qs.isEmpty
        ? '/api/me/bookmarks'
        : '/api/me/bookmarks?${encodeQuery(qs)}';
    final res = await _api.get(path) as Map<String, dynamic>;
    final page = BookmarkListPage.fromJson(res);
    if (before == null) {
      await _localDb.saveBookmarks(page);
    }
    return page;
  }

  Future<BookmarkListPage?> getCachedBookmarks() => _localDb.getBookmarks();

  BookmarkListPage? getCachedBookmarksSync() => _localDb.getBookmarksSync();
}
