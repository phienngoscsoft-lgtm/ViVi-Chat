import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/bookmark_repository.dart';
import '../../../data/models/bookmark_entry.dart';

/// US5 — Danh sách màn "Tin nhắn quan trọng". Dùng `ref.invalidate()` khi
/// bookmark toggle ở DM để màn này thấy update.
final bookmarksProvider =
    AsyncNotifierProvider.autoDispose<BookmarksNotifier, BookmarkListPage>(() {
      return BookmarksNotifier();
    });

class BookmarksNotifier extends AutoDisposeAsyncNotifier<BookmarkListPage> {
  static const int _pageSize = 30;

  /// Chặn nhiều lượt tải-thêm chồng nhau khi người dùng cuộn nhanh tới đáy.
  bool _loadingMore = false;

  @override
  FutureOr<BookmarkListPage> build() {
    final repo = ref.watch(bookmarkRepositoryProvider);
    final cached = repo.getCachedBookmarksSync();
    _fetchFresh();
    if (cached != null) {
      return cached;
    }
    return repo.listBookmarks(limit: _pageSize);
  }

  Future<void> _fetchFresh() async {
    try {
      final repo = ref.read(bookmarkRepositoryProvider);
      final fresh = await repo.listBookmarks(limit: _pageSize);
      state = AsyncValue.data(fresh);
    } catch (e, stack) {
      if (!state.hasValue) {
        state = AsyncValue.error(e, stack);
      }
    }
  }

  /// Nối trang kế tiếp vào cuối danh sách. Không có gì để tải hoặc đang tải dở
  /// → không làm gì (an toàn khi gọi từ scroll listener).
  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.nextBefore == null) {
      return;
    }
    if (_loadingMore) return;
    _loadingMore = true;
    try {
      final repo = ref.read(bookmarkRepositoryProvider);
      final next = await repo.listBookmarks(
        limit: _pageSize,
        before: current.nextBefore,
      );
      final latest = state.valueOrNull ?? current;
      state = AsyncValue.data(
        BookmarkListPage(
          items: [...latest.items, ...next.items],
          nextBefore: next.nextBefore,
          hasMore: next.hasMore,
        ),
      );
    } finally {
      _loadingMore = false;
    }
  }

  /// Bỏ đánh dấu ngay trong danh sách — optimistic, lỗi thì trả entry về chỗ cũ.
  /// Dùng cho những tin không mở được nữa (đã thu hồi) mà người dùng muốn dọn.
  Future<void> removeBookmark(String messageId) async {
    final current = state.valueOrNull;
    if (current == null) return;

    state = AsyncValue.data(
      BookmarkListPage(
        items: current.items
            .where((e) => e.message.id != messageId)
            .toList(growable: false),
        nextBefore: current.nextBefore,
        hasMore: current.hasMore,
      ),
    );
    try {
      await ref.read(bookmarkRepositoryProvider).setBookmark(messageId, false);
    } catch (_) {
      state = AsyncValue.data(current);
      rethrow;
    }
  }
}
