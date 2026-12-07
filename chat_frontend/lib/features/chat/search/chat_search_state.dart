import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/message_repository.dart';

/// Feature 018 — Trạng thái panel "Tìm kiếm trong trò chuyện" mở/đóng.
/// Wide-layout: toggle exclusive với `infoPanelOpenProvider` (xem chat_shell).
final chatSearchOpenProvider = StateProvider<bool>((ref) => false);

/// Tracks the active highlighted search result index on mobile/narrow layout.
final activeSearchIndexProvider = StateProvider.family<int, String>(
  (ref, peerId) => -1,
);

class MessageHighlight {
  final String messageId;
  final String peerId;
  const MessageHighlight({required this.messageId, required this.peerId});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MessageHighlight &&
          runtimeType == other.runtimeType &&
          messageId == other.messageId &&
          peerId == other.peerId;

  @override
  int get hashCode => messageId.hashCode ^ peerId.hashCode;
}

/// Feature 018 — Khi user click một result, ChatScreen subscribe provider
/// này để scroll tới tin gốc + highlight 2s. Set null sau khi áp dụng xong.
final highlightedMessageIdProvider = StateProvider<MessageHighlight?>(
  (ref) => null,
);

enum SearchScope { text, file }

extension SearchScopeApi on SearchScope {
  String get api => name; // "text" | "file"
}

class ChatSearchState {
  final String query;
  final String? senderId;
  final DateTime? from;
  final DateTime? to;
  final SearchScope scope;
  final List<SearchHit> results;
  final DateTime? nextBefore;
  final bool loading;
  final bool hasMore;
  final Object? error;

  const ChatSearchState({
    this.query = '',
    this.senderId,
    this.from,
    this.to,
    this.scope = SearchScope.text,
    this.results = const [],
    this.nextBefore,
    this.loading = false,
    this.hasMore = false,
    this.error,
  });

  bool get isInitial => query.isEmpty && !loading && results.isEmpty;
  bool get hasActiveFilter => senderId != null || from != null || to != null;

  ChatSearchState copyWith({
    String? query,
    Object? senderId = _sentinel,
    Object? from = _sentinel,
    Object? to = _sentinel,
    SearchScope? scope,
    List<SearchHit>? results,
    Object? nextBefore = _sentinel,
    bool? loading,
    bool? hasMore,
    Object? error = _sentinel,
  }) {
    return ChatSearchState(
      query: query ?? this.query,
      senderId: identical(senderId, _sentinel)
          ? this.senderId
          : senderId as String?,
      from: identical(from, _sentinel) ? this.from : from as DateTime?,
      to: identical(to, _sentinel) ? this.to : to as DateTime?,
      scope: scope ?? this.scope,
      results: results ?? this.results,
      nextBefore: identical(nextBefore, _sentinel)
          ? this.nextBefore
          : nextBefore as DateTime?,
      loading: loading ?? this.loading,
      hasMore: hasMore ?? this.hasMore,
      error: identical(error, _sentinel) ? this.error : error,
    );
  }

  static const Object _sentinel = Object();
}

/// Notifier search per-peerId. Debounce 300ms khi gõ keyword; reset list khi
/// đổi filter (senderId/from/to/scope).
class ChatSearchNotifier
    extends FamilyAsyncNotifier<ChatSearchState, String> /* peerId */ {
  static const _debounce = Duration(milliseconds: 300);
  Timer? _debounceTimer;

  @override
  Future<ChatSearchState> build(String arg) async {
    ref.onDispose(() => _debounceTimer?.cancel());
    return const ChatSearchState();
  }

  void setQuery(String q) {
    final current = state.value ?? const ChatSearchState();
    state = AsyncData(current.copyWith(query: q));
    _debounceTimer?.cancel();
    if (q.trim().isEmpty) {
      state = AsyncData(
        current.copyWith(
          query: q,
          results: [],
          nextBefore: null,
          hasMore: false,
        ),
      );
      return;
    }
    _debounceTimer = Timer(_debounce, () => _fetch(reset: true));
  }

  void setSender(String? senderId) {
    final current = state.value ?? const ChatSearchState();
    state = AsyncData(current.copyWith(senderId: senderId));
    if (current.query.trim().isNotEmpty) _fetch(reset: true);
  }

  void setDateRange(DateTime? from, DateTime? to) {
    final current = state.value ?? const ChatSearchState();
    state = AsyncData(current.copyWith(from: from, to: to));
    if (current.query.trim().isNotEmpty) _fetch(reset: true);
  }

  void setScope(SearchScope scope) {
    final current = state.value ?? const ChatSearchState();
    state = AsyncData(current.copyWith(scope: scope));
    if (current.query.trim().isNotEmpty) _fetch(reset: true);
  }

  /// Load thêm trang sau (gọi khi user scroll xuống cuối).
  Future<void> loadMore() async {
    final current = state.value ?? const ChatSearchState();
    if (current.loading || !current.hasMore || current.nextBefore == null) {
      return;
    }
    await _fetch(reset: false);
  }

  Future<void> _fetch({required bool reset}) async {
    final current = state.value ?? const ChatSearchState();
    if (current.query.trim().isEmpty) return;
    state = AsyncData(current.copyWith(loading: true, error: null));
    try {
      final page = await ref
          .read(messageRepositoryProvider)
          .searchInDm(
            arg,
            q: current.query.trim(),
            senderId: current.senderId,
            from: current.from,
            to: current.to,
            scope: current.scope.api,
            before: reset ? null : current.nextBefore,
          );
      final merged = reset ? page.items : [...current.results, ...page.items];
      state = AsyncData(
        current.copyWith(
          results: merged,
          nextBefore: page.nextBefore,
          hasMore: page.nextBefore != null,
          loading: false,
        ),
      );
    } catch (e) {
      state = AsyncData(current.copyWith(loading: false, error: e));
    }
  }

  /// Reset toàn bộ filter + result; giữ query rỗng.
  void clearAll() {
    state = const AsyncData(ChatSearchState());
  }
}

final chatSearchProvider =
    AsyncNotifierProvider.family<ChatSearchNotifier, ChatSearchState, String>(
      ChatSearchNotifier.new,
    );
