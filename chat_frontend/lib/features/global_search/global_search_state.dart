import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/message_search_filter.dart';
import '../../data/models/file_search_filter.dart';
import '../../data/models/search_result.dart';
import '../../data/search_repository.dart';
import '../../core/errors/user_facing_error.dart';
import '../../core/l10n/current_l10n.dart';

/// Cờ "panel search đang hiển thị trong cột trái" — bật khi user bấm vào ô
/// "Tìm kiếm" ở header, tắt khi user bấm "Đóng" hoặc chọn một hit.
///
/// Dùng [StateProvider] thay vì autoDispose: ConversationsScreen luôn watch
/// nên không có nguy cơ leak; ngược lại không-autoDispose giúp state không bị
/// reset khi user chuyển sang chat detail rồi quay lại (mong muốn: tab ngoài
/// pane đóng = state về false, mở lại là một session mới sạch).
final searchPaneOpenProvider = StateProvider<bool>((ref) => false);

/// Một tab trong global search. Thứ tự enum = thứ tự hiển thị trong TabBar.
enum SearchTab { all, contacts, messages, files }

/// Snapshot UI state cho một query/tab. Tách rời theo tab để switch tab không
/// phá kết quả tab khác (vd: vừa xem messages, switch sang contacts rồi quay
/// về không phải đợi load lại).
@immutable
class TabState {
  final bool loading;
  final SearchResult result;
  final String? error;

  const TabState({
    this.loading = false,
    this.result = SearchResult.empty,
    this.error,
  });

  TabState copyWith({bool? loading, SearchResult? result, String? error}) =>
      TabState(
        loading: loading ?? this.loading,
        result: result ?? this.result,
        error: error,
      );

  static const empty = TabState();
}

/// Cache 1 entry per scope. Mỗi entry gắn liền với một query — sang query mới
/// thì invalidate hết.
@immutable
class GlobalSearchState {
  final String query;
  final SearchTab activeTab;
  final Map<SearchScope, TabState> byScope;

  /// Bộ lọc cho tab Tin nhắn. Chỉ áp dụng khi scope=messages — server đã
  /// ignore filter ở scope khác, nhưng giữ ở state cho tiện restore khi user
  /// chuyển tab qua-lại.
  final MessageSearchFilter messageFilter;

  /// Bộ lọc cho tab File.
  final FileSearchFilter fileFilter;

  const GlobalSearchState({
    required this.query,
    required this.activeTab,
    required this.byScope,
    required this.messageFilter,
    required this.fileFilter,
  });

  factory GlobalSearchState.initial() => const GlobalSearchState(
    query: '',
    activeTab: SearchTab.all,
    byScope: {
      SearchScope.all: TabState.empty,
      SearchScope.contacts: TabState.empty,
      SearchScope.messages: TabState.empty,
      SearchScope.files: TabState.empty,
    },
    messageFilter: MessageSearchFilter.empty,
    fileFilter: FileSearchFilter.empty,
  );

  TabState tabFor(SearchTab tab) {
    final scope = _scopeOf(tab);
    if (scope == null) return TabState.empty;
    return byScope[scope] ?? TabState.empty;
  }

  GlobalSearchState copyWith({
    String? query,
    SearchTab? activeTab,
    Map<SearchScope, TabState>? byScope,
    MessageSearchFilter? messageFilter,
    FileSearchFilter? fileFilter,
  }) => GlobalSearchState(
    query: query ?? this.query,
    activeTab: activeTab ?? this.activeTab,
    byScope: byScope ?? this.byScope,
    messageFilter: messageFilter ?? this.messageFilter,
    fileFilter: fileFilter ?? this.fileFilter,
  );
}

/// Map tab → scope server hiểu.
SearchScope? _scopeOf(SearchTab tab) => switch (tab) {
  SearchTab.all => SearchScope.all,
  SearchTab.contacts => SearchScope.contacts,
  SearchTab.messages => SearchScope.messages,
  SearchTab.files => SearchScope.files,
};

/// Controller orchestrate global search:
///   - debounce input 300ms để không spam HTTP khi gõ;
///   - mỗi tab gọi 1 scope riêng, cache theo (query, scope) trong [GlobalSearchState];
///   - chuyển tab → fetch scope tương ứng nếu chưa cache.
class GlobalSearchController extends StateNotifier<GlobalSearchState> {
  GlobalSearchController(this._repo) : super(GlobalSearchState.initial());

  static const _debounce = Duration(milliseconds: 300);

  final SearchRepository _repo;
  Timer? _timer;
  int _seq = 0;

  /// Gõ input — debounce rồi fetch theo tab hiện tại.
  void onQueryChanged(String value) {
    _timer?.cancel();
    final trimmed = value.trim();
    if (trimmed == state.query) return;

    // Reset cache cho query mới — kể cả khi rỗng (để UI hiện trạng thái initial).
    state = state.copyWith(
      query: trimmed,
      byScope: const {
        SearchScope.all: TabState.empty,
        SearchScope.contacts: TabState.empty,
        SearchScope.messages: TabState.empty,
        SearchScope.files: TabState.empty,
      },
    );
    if (trimmed.isEmpty) return;
    _timer = Timer(_debounce, () => _fetch(state.activeTab));
  }

  /// Bấm clear — về initial state, huỷ debounce/fetch đang chờ.
  void clear() {
    _timer?.cancel();
    _seq++;
    state = GlobalSearchState.initial().copyWith(activeTab: state.activeTab);
  }

  /// Switch tab — fetch nếu tab mới chưa có data cho query hiện tại.
  void setTab(SearchTab tab) {
    if (tab == state.activeTab) return;
    state = state.copyWith(activeTab: tab);
    final scope = _scopeOf(tab);
    if (scope == null || state.query.isEmpty) return;
    final cached = state.byScope[scope] ?? TabState.empty;
    if (cached.result.query == state.query && cached.error == null) return;
    _fetch(tab);
  }

  /// Đổi bộ lọc cho tab Tin nhắn. Invalidate cache scope=messages và refetch
  /// nếu user đang ở tab đó. Scope khác không bị ảnh hưởng (filter chỉ áp
  /// dụng cho tin nhắn).
  void setMessageFilter(MessageSearchFilter filter) {
    if (filter == state.messageFilter) return;
    final invalidated = {
      ...state.byScope,
      SearchScope.messages: TabState.empty,
    };
    state = state.copyWith(messageFilter: filter, byScope: invalidated);
    if (state.query.isNotEmpty && state.activeTab == SearchTab.messages) {
      _fetch(SearchTab.messages);
    }
  }

  /// Đổi bộ lọc cho tab File. Invalidate cache scope=files và refetch
  /// nếu user đang ở tab đó.
  void setFileFilter(FileSearchFilter filter) {
    if (filter == state.fileFilter) return;
    final invalidated = {...state.byScope, SearchScope.files: TabState.empty};
    state = state.copyWith(fileFilter: filter, byScope: invalidated);
    if (state.query.isNotEmpty && state.activeTab == SearchTab.files) {
      _fetch(SearchTab.files);
    }
  }

  Future<void> _fetch(SearchTab tab) async {
    final scope = _scopeOf(tab);
    if (scope == null) return;
    final q = state.query;
    if (q.isEmpty) return;

    final mySeq = ++_seq;
    state = _updateScope(scope, (prev) => prev.copyWith(loading: true));

    try {
      final MessageSearchFilter filterToSend;
      if (scope == SearchScope.messages) {
        filterToSend = state.messageFilter;
      } else if (scope == SearchScope.files) {
        filterToSend = MessageSearchFilter(
          from: state.fileFilter.from,
          to: state.fileFilter.to,
        );
      } else {
        filterToSend = MessageSearchFilter.empty;
      }

      var result = await _repo.search(
        q,
        scope: scope,
        // Chỉ gửi filter khi đang fetch messages/files; scope khác bỏ qua để
        // không tạo entropy không cần thiết trên URL.
        filter: filterToSend,
      );

      if (scope == SearchScope.files && state.fileFilter.fileType != null) {
        final type = state.fileFilter.fileType!.toLowerCase();
        final filteredMessages = result.messages.where((m) {
          final filename = m.snippet.toLowerCase();
          if (type == 'pdf') {
            return filename.endsWith('.pdf');
          } else if (type == 'word') {
            return filename.endsWith('.doc') || filename.endsWith('.docx');
          } else if (type == 'excel') {
            return filename.endsWith('.xls') ||
                filename.endsWith('.xlsx') ||
                filename.endsWith('.csv');
          } else if (type == 'powerpoint') {
            return filename.endsWith('.ppt') || filename.endsWith('.pptx');
          }
          return true;
        }).toList();
        result = SearchResult(
          query: result.query,
          contacts: result.contacts,
          messages: filteredMessages,
        );
      }

      if (mySeq != _seq) return; // bị huỷ bởi query mới hoặc clear
      state = _updateScope(
        scope,
        (_) => TabState(loading: false, result: result),
      );
    } catch (e) {
      if (mySeq != _seq) return;
      state = _updateScope(
        scope,
        (_) => TabState(
          loading: false,
          result: SearchResult.empty,
          error: currentL10n().searchFailed(friendlyErrorMessage(e)),
        ),
      );
    }
  }

  GlobalSearchState _updateScope(
    SearchScope scope,
    TabState Function(TabState prev) update,
  ) {
    final prev = state.byScope[scope] ?? TabState.empty;
    final next = update(prev);
    return state.copyWith(byScope: {...state.byScope, scope: next});
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final globalSearchControllerProvider =
    StateNotifierProvider.autoDispose<
      GlobalSearchController,
      GlobalSearchState
    >((ref) => GlobalSearchController(ref.watch(searchRepositoryProvider)));
