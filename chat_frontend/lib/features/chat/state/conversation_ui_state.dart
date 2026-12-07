import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'active_peer_state.dart';
import '../../../data/conversation_repository.dart';
import 'conversations_notifier.dart';
import '../../../core/utils/diag_log.dart';
import '../../../services/account_scoped_prefs.dart';
import '../../../services/auth_storage.dart';
import '../../../data/models/conversation_summary.dart';

/// Tab phân loại của list hội thoại — clone từ Zalo.
/// "Ưu tiên" = tất cả người dùng thật; "Khác" = OA / spam (mock rỗng).
enum ConversationTab { uuTien, khac }

/// Kiểm tra xem một hội thoại có thuộc mục "Khác" hay không.
bool isConversationInKhac(ConversationSummary item, ConversationUiState ui) {
  final isOaOrBot =
      !item.isRoom &&
      item.peer != null &&
      (item.peer!.username.startsWith('oa_') ||
          item.peer!.username.startsWith('bot_') ||
          item.peer!.username.startsWith('system_'));

  final isMoved =
      item.isMovedToKhac ||
      ui.movedToKhac.contains(item.conversationId) ||
      (item.peer != null && ui.movedToKhac.contains(item.peer!.id));

  return isOaOrBot || isMoved;
}

/// State UI cho list hội thoại — những thứ KHÔNG đến từ backend:
/// unread mock (cho demo), tab đang chọn, các cuộc hội thoại bị ẩn/xóa,
/// hoặc thủ công chuyển nhóm.
class ConversationUiState {
  const ConversationUiState({
    this.unreadOverride = const {},
    this.activeTab = ConversationTab.uuTien,
    this.hiddenConversations = const {},
    this.movedToKhac = const {},
    this.selectedFilterTag,
    this.filterUnread = false,
    this.selectedFilterTags = const {},
    this.hasUnreadMention = const {},
  });

  final Map<String, int> unreadOverride;
  final ConversationTab activeTab;
  final Set<String> hiddenConversations;
  final Set<String> movedToKhac;
  final String? selectedFilterTag;
  final bool filterUnread;
  final Set<String> selectedFilterTags;
  final Map<String, bool> hasUnreadMention;

  ConversationUiState copyWith({
    Map<String, int>? unreadOverride,
    ConversationTab? activeTab,
    Set<String>? hiddenConversations,
    Set<String>? movedToKhac,
    String? selectedFilterTag,
    bool clearFilterTag = false,
    bool? filterUnread,
    Set<String>? selectedFilterTags,
    Map<String, bool>? hasUnreadMention,
  }) {
    return ConversationUiState(
      unreadOverride: unreadOverride ?? this.unreadOverride,
      activeTab: activeTab ?? this.activeTab,
      hiddenConversations: hiddenConversations ?? this.hiddenConversations,
      movedToKhac: movedToKhac ?? this.movedToKhac,
      selectedFilterTag: clearFilterTag
          ? null
          : (selectedFilterTag ?? this.selectedFilterTag),
      filterUnread: filterUnread ?? this.filterUnread,
      selectedFilterTags: selectedFilterTags ?? this.selectedFilterTags,
      hasUnreadMention: hasUnreadMention ?? this.hasUnreadMention,
    );
  }
}

class ConversationUiNotifier extends StateNotifier<ConversationUiState> {
  /// Khoá dùng chung của bản cũ — nay chỉ còn là điểm xuất phát để
  /// [AccountScopedPrefs] di trú sang khoá có id người dùng.
  static const String _hiddenConversationsKey = 'hidden_conversations';
  static const String _movedToKhacKey = 'moved_to_khac';

  final Ref _ref;

  /// `null` khi chưa đăng nhập — lúc đó không đọc và cũng không ghi gì xuống
  /// máy, vì dữ liệu không có chủ để mà thuộc về.
  final String? _accountId;

  ConversationUiNotifier(this._ref, this._accountId)
    : super(const ConversationUiState()) {
    _loadFromPrefs();
  }

  /// Khoá đã gắn id người dùng, hoặc `null` khi chưa đăng nhập — người gọi hiểu
  /// `null` là "bỏ qua, không đọc/ghi gì".
  Future<String?> _scopedKey(String sharedKey) async {
    final accountId = _accountId;
    if (accountId == null) return null;
    final prefs = await SharedPreferences.getInstance();
    return AccountScopedPrefs.resolveKey(prefs, sharedKey, accountId);
  }

  Future<void> _loadFromPrefs() async {
    try {
      final hiddenKey = await _scopedKey(_hiddenConversationsKey);
      final khacKey = await _scopedKey(_movedToKhacKey);
      if (hiddenKey == null || khacKey == null) return;

      final prefs = await SharedPreferences.getInstance();
      final hidden = prefs.getStringList(hiddenKey)?.toSet() ?? {};
      final khac = prefs.getStringList(khacKey)?.toSet() ?? {};

      state = state.copyWith(hiddenConversations: hidden, movedToKhac: khac);
    } catch (e) {
      debugPrint('Failed to load UI state from preferences: $e');
    }
  }

  Future<void> togglePin(String conversationId, bool isPinned) async {
    try {
      // 1. Gọi API backend cập nhật trạng thái ghim
      await _ref
          .read(conversationRepositoryProvider)
          .pinConversation(conversationId, !isPinned);
      // 2. Cập nhật cục bộ trong memory
      _ref
          .read(conversationsProvider.notifier)
          .togglePinInMemory(conversationId, !isPinned);
    } catch (e) {
      debugPrint('ConversationUiState togglePin failed: $e');
    }
  }

  Future<void> markReadLocally(String conversationIdOrPeerId) async {
    await Future.delayed(Duration.zero);
    DiagLog.log('[ZERO] markReadLocally($conversationIdOrPeerId)');
    final next = {...state.unreadOverride}..[conversationIdOrPeerId] = 0;
    final nextMentions = {...state.hasUnreadMention}
      ..[conversationIdOrPeerId] = false;
    state = state.copyWith(
      unreadOverride: next,
      hasUnreadMention: nextMentions,
    );
    _ref
        .read(conversationsProvider.notifier)
        .markReadInMemory(conversationIdOrPeerId);
  }

  Future<void> markAllAsReadLocally({ConversationTab? tab}) async {
    await Future.delayed(Duration.zero);
    DiagLog.log('[ZERO] markAllAsReadLocally(tab: $tab)');
    final next = <String, int>{};
    final nextMentions = <String, bool>{};
    state.unreadOverride.forEach((key, value) {
      next[key] = 0;
    });
    state.hasUnreadMention.forEach((key, value) {
      nextMentions[key] = false;
    });

    final conversationsAsync = _ref.read(conversationsProvider);
    if (conversationsAsync.hasValue) {
      final list = conversationsAsync.value ?? [];
      for (final c in list) {
        if (tab != null) {
          final inKhac = isConversationInKhac(c, state);
          if (tab == ConversationTab.uuTien && inKhac) continue;
          if (tab == ConversationTab.khac && !inKhac) continue;
        }
        final chatId = c.chatKey;
        next[chatId] = 0;
        nextMentions[chatId] = false;
      }
    }
    state = state.copyWith(
      unreadOverride: next,
      hasUnreadMention: nextMentions,
    );
    _ref
        .read(conversationsProvider.notifier)
        .markAllAsReadInMemory(
          filter: tab != null
              ? (c) {
                  final inKhac = isConversationInKhac(c, state);
                  return tab == ConversationTab.uuTien ? !inKhac : inKhac;
                }
              : null,
        );
  }

  Future<void> markRead(String conversationIdOrPeerId) async {
    // Tránh lỗi setState/rebuild khi gọi trong initState/build phase
    await Future.delayed(Duration.zero);

    // 1. Optimistic Update cục bộ: xoá badge ngay lập tức
    final next = {...state.unreadOverride}..[conversationIdOrPeerId] = 0;
    final nextMentions = {...state.hasUnreadMention}
      ..[conversationIdOrPeerId] = false;
    state = state.copyWith(
      unreadOverride: next,
      hasUnreadMention: nextMentions,
    );

    // 2. Persist xuống backend — nguồn sự thật để reload/restart không mất
    // trạng thái đã-đọc. Nếu bỏ qua bước này, badge chỉ tắt in-memory và sẽ
    // hiện lại sau khi reload.
    final resolvedConversationId = await _resolveConversationId(
      conversationIdOrPeerId,
    );
    if (resolvedConversationId == null) return;

    try {
      await _ref
          .read(conversationRepositoryProvider)
          .markConversationAsRead(resolvedConversationId);
      _ref
          .read(conversationsProvider.notifier)
          .markReadInMemory(resolvedConversationId);
    } catch (e) {
      debugPrint('Failed to mark conversation as read: $e');
    }
  }

  /// Tìm conversationId thực tế từ [conversationIdOrPeerId] để gọi API backend.
  ///
  /// Đầu vào có thể là conversationId (tiền tố `c_`) hoặc peerId của một DM.
  /// Trả `null` nếu không resolve được.
  ///
  /// QUAN TRỌNG: chuỗi rỗng luôn được coi là CHƯA resolve. `activePeer`
  /// .conversationId có thể tạm rỗng (placeholder do chat_screen set trước khi
  /// `_setActivePeer` điền đủ); nếu short-circuit theo giá trị rỗng này thì
  /// backend markAsRead bị bỏ qua và trạng thái đã-đọc không được persist.
  Future<String?> _resolveConversationId(String conversationIdOrPeerId) async {
    if (conversationIdOrPeerId.startsWith('c_')) {
      return conversationIdOrPeerId;
    }

    // (a) activePeer — bỏ qua khi conversationId còn rỗng (placeholder).
    final activePeer = _ref.read(activePeerStateProvider);
    if (activePeer != null &&
        activePeer.peerId == conversationIdOrPeerId &&
        activePeer.conversationId.isNotEmpty) {
      return activePeer.conversationId;
    }

    // (b) Danh sách hội thoại đang có trong bộ nhớ.
    final list = _ref.read(conversationsProvider).valueOrNull ?? [];
    for (final c in list) {
      final matches =
          c.conversationId == conversationIdOrPeerId ||
          c.peer?.id == conversationIdOrPeerId;
      if (matches && c.conversationId.isNotEmpty) {
        return c.conversationId;
      }
    }

    // (c) Cuối cùng: hỏi backend theo peerId.
    try {
      final info = await _ref
          .read(conversationRepositoryProvider)
          .getConversationInfoByPeer(conversationIdOrPeerId);
      return info.conversationId.isNotEmpty ? info.conversationId : null;
    } catch (e) {
      debugPrint('Failed to resolve conversation info by peer: $e');
      return null;
    }
  }

  Future<void> markAllAsRead({ConversationTab? tab}) async {
    // Tránh lỗi setState/rebuild khi gọi trong initState/build phase
    await Future.delayed(Duration.zero);

    // 1. Optimistic Update cục bộ: Xóa toàn bộ số chưa đọc hiển thị ở giao diện
    final next = <String, int>{};
    final nextMentions = <String, bool>{};
    state.unreadOverride.forEach((key, value) {
      next[key] = 0;
    });
    state.hasUnreadMention.forEach((key, value) {
      nextMentions[key] = false;
    });

    final conversationsAsync = _ref.read(conversationsProvider);
    final List<String> apiConversationIds = [];

    if (conversationsAsync.hasValue) {
      final list = conversationsAsync.value ?? [];
      for (final c in list) {
        if (tab != null) {
          final inKhac = isConversationInKhac(c, state);
          if (tab == ConversationTab.uuTien && inKhac) continue;
          if (tab == ConversationTab.khac && !inKhac) continue;
        }
        final chatId = c.chatKey;
        next[chatId] = 0;
        nextMentions[chatId] = false;
        if (c.conversationId.isNotEmpty) {
          apiConversationIds.add(c.conversationId);
        }
      }
    }
    state = state.copyWith(
      unreadOverride: next,
      hasUnreadMention: nextMentions,
    );

    // 2. Gọi API backend
    try {
      if (tab == null) {
        await _ref
            .read(conversationRepositoryProvider)
            .markAllConversationsAsRead();
      } else {
        // Backend không có markAllByTab, nên ta tự gọi markAsRead từng cuộc
        // hoặc chờ backend bổ sung. Tạm thời gọi API markAsRead cho từng ID.
        // Thực tế có thể gây chậm nếu có quá nhiều, nhưng hiện tại là cách an toàn.
        await Future.wait(
          apiConversationIds.map(
            (id) => _ref
                .read(conversationRepositoryProvider)
                .markConversationAsRead(id),
          ),
        );
      }

      _ref
          .read(conversationsProvider.notifier)
          .markAllAsReadInMemory(
            filter: tab != null
                ? (c) {
                    final inKhac = isConversationInKhac(c, state);
                    return tab == ConversationTab.uuTien ? !inKhac : inKhac;
                  }
                : null,
          );
    } catch (e) {
      debugPrint('Failed to mark all conversations as read: $e');
    }
  }

  Future<void> markUnread(String conversationIdOrPeerId) async {
    await Future.delayed(Duration.zero);

    // 1. Optimistic Update cục bộ: hiện badge chưa đọc ngay
    final next = {...state.unreadOverride}..[conversationIdOrPeerId] = 1;
    state = state.copyWith(unreadOverride: next);

    // 2. Persist xuống backend để không mất trạng thái khi reload/restart
    final resolvedConversationId = await _resolveConversationId(
      conversationIdOrPeerId,
    );
    if (resolvedConversationId == null) return;

    try {
      await _ref
          .read(conversationRepositoryProvider)
          .markConversationAsUnread(resolvedConversationId);
      _ref
          .read(conversationsProvider.notifier)
          .markUnreadInMemory(resolvedConversationId);
    } catch (e) {
      debugPrint('Failed to mark conversation as unread: $e');
    }
  }

  Future<void> muteConversation(
    String conversationId,
    int? durationMinutes,
  ) async {
    try {
      await _ref
          .read(conversationRepositoryProvider)
          .muteConversation(conversationId, durationMinutes);
      _ref
          .read(conversationsProvider.notifier)
          .muteConversationInMemory(conversationId, durationMinutes);
    } catch (e) {
      debugPrint('Failed to mute/unmute conversation: $e');
    }
  }

  /// Ẩn hội thoại khỏi danh sách — CHỈ trên máy này (SharedPreferences). Việc xóa
  /// hội thoại thật đi qua `ConversationRepository.deleteConversation` và đồng
  /// bộ tới mọi thiết bị.
  Future<void> hideConversationLocally(String conversationId) async {
    final next = {...state.hiddenConversations}..add(conversationId);
    state = state.copyWith(hiddenConversations: next);
    await _saveHiddenConversations(next);
  }

  /// Bỏ ẩn một cuộc trò chuyện
  Future<void> unhideConversationLocally(String conversationId) async {
    final next = {...state.hiddenConversations}..remove(conversationId);
    state = state.copyWith(hiddenConversations: next);
    await _saveHiddenConversations(next);
  }

  Future<void> _saveHiddenConversations(Set<String> hidden) async {
    try {
      final key = await _scopedKey(_hiddenConversationsKey);
      if (key == null) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(key, hidden.toList());
    } catch (e) {
      debugPrint('Failed to save hidden_conversations: $e');
    }
  }

  /// Bỏ ẩn toàn bộ cuộc trò chuyện (khi xóa mã PIN)
  Future<void> unhideAllConversationsLocally() async {
    state = state.copyWith(hiddenConversations: const {});
    try {
      final key = await _scopedKey(_hiddenConversationsKey);
      if (key == null) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (e) {
      debugPrint('Failed to clear hidden_conversations: $e');
    }
  }

  Future<void> toggleMoveToKhac(String conversationId, bool value) async {
    final next = {...state.movedToKhac};
    if (value) {
      next.add(conversationId);
    } else {
      next.remove(conversationId);
    }
    state = state.copyWith(movedToKhac: next);
    try {
      await _ref
          .read(conversationRepositoryProvider)
          .moveConversationToKhac(conversationId, value);
      _ref
          .read(conversationsProvider.notifier)
          .toggleMoveToKhacInMemory(conversationId, value);
      final key = await _scopedKey(_movedToKhacKey);
      if (key == null) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(key, next.toList());
    } catch (e) {
      debugPrint('Failed to save moved_to_khac: $e');
    }
  }

  Future<void> assignTag(String conversationId, String? tagId) async {
    try {
      await _ref
          .read(conversationRepositoryProvider)
          .tagConversation(conversationId, tagId);
      _ref
          .read(conversationsProvider.notifier)
          .assignTagInMemory(conversationId, tagId);
    } catch (e) {
      debugPrint('Failed to save conversation_tags: $e');
    }
  }

  void filterByTag(String? tagId) {
    if (tagId == null) {
      state = state.copyWith(clearFilterTag: true, selectedFilterTags: {});
    } else {
      state = state.copyWith(
        selectedFilterTag: tagId,
        selectedFilterTags: {tagId},
      );
    }
  }

  void setFilterUnread(bool value) {
    state = state.copyWith(filterUnread: value);
  }

  void toggleFilterTag(String tag) {
    final next = {...state.selectedFilterTags};
    if (next.contains(tag)) {
      next.remove(tag);
    } else {
      next.add(tag);
    }
    state = state.copyWith(selectedFilterTags: next);
  }

  void clearAllFilters() {
    state = state.copyWith(
      filterUnread: false,
      selectedFilterTags: {},
      clearFilterTag: true,
    );
  }

  void incrementUnread(String peerId, {int initialCount = 0}) {
    final current = state.unreadOverride[peerId] ?? initialCount;
    final next = {...state.unreadOverride}..[peerId] = current + 1;
    state = state.copyWith(unreadOverride: next);
  }

  void setHasUnreadMention(String peerId, bool value) {
    final next = {...state.hasUnreadMention}..[peerId] = value;
    state = state.copyWith(hasUnreadMention: next);
  }

  void setTab(ConversationTab tab) {
    if (state.activeTab == tab) return;
    state = state.copyWith(activeTab: tab);
  }
}

final conversationUiProvider =
    StateNotifierProvider<ConversationUiNotifier, ConversationUiState>((ref) {
      // Ghim/ẩn/gán thẻ là lựa chọn của một người dùng cụ thể — dựng lại
      // notifier (và nạp lại prefs theo đúng khoá) khi đổi chủ phiên.
      return ConversationUiNotifier(ref, ref.watch(currentAccountIdProvider));
    });

/// Ảnh chụp số tin chưa đọc TẠI thời điểm mở một hội thoại (key = peerId hoặc
/// conversationId), ghi ngay trước khi `markRead` xoá badge. ChatScreen đọc &
/// tiêu thụ giá trị này để cuộn tới tin chưa đọc đầu tiên — tránh đua với việc
/// markRead (cả eager ở list tap lẫn optimistic) làm số chưa đọc về 0 trước khi
/// màn chat kịp đọc. Map rỗng khi không có ảnh chụp (vd mở từ deep-link).
final pendingUnreadSnapshotProvider = StateProvider<Map<String, int>>((ref) {
  ref.watch(currentAccountIdProvider);
  return const {};
});

final priorityUnreadCountProvider = Provider.autoDispose<int>((ref) {
  final conversationsAsync = ref.watch(conversationsProvider);
  final uiState = ref.watch(conversationUiProvider);
  return conversationsAsync.maybeWhen(
    data: (list) {
      return list.fold<int>(0, (sum, c) {
        if (c.isMutedNow()) return sum;
        if (c.isSelf) return sum;
        if (isConversationInKhac(c, uiState)) return sum;
        final chatId = c.chatKey;
        final unread = uiState.unreadOverride[chatId] ?? c.unreadCount;
        return sum + unread;
      });
    },
    orElse: () => 0,
  );
});

final otherUnreadCountProvider = Provider.autoDispose<int>((ref) {
  final conversationsAsync = ref.watch(conversationsProvider);
  final uiState = ref.watch(conversationUiProvider);
  return conversationsAsync.maybeWhen(
    data: (list) {
      return list.fold<int>(0, (sum, c) {
        if (c.isMutedNow()) return sum;
        if (c.isSelf) return sum;
        if (!isConversationInKhac(c, uiState)) return sum;
        final chatId = c.chatKey;
        final unread = uiState.unreadOverride[chatId] ?? c.unreadCount;
        return sum + unread;
      });
    },
    orElse: () => 0,
  );
});

final totalUnreadCountProvider = Provider.autoDispose<int>((ref) {
  final priority = ref.watch(priorityUnreadCountProvider);
  final other = ref.watch(otherUnreadCountProvider);
  return priority + other;
});
