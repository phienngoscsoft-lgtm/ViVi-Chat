import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/message_repository.dart';
import '../../../data/bookmark_repository.dart';
import '../../../services/auth_storage.dart';
import '../../../services/chat_channel.dart';
import 'bookmarks_notifier.dart';
import '../../../data/models/message.dart';

/// Một entry trong map pin của state — chỉ cần metadata, message data sống ở
/// danh sách `_messages` trong chat screen.
class PinEntry {
  const PinEntry({required this.pinnedBy, required this.pinnedAt});

  final String pinnedBy;
  final int pinnedAt;
}

/// State UI cho phần tương tác trong một cuộc trò chuyện.
///
/// `messageReactions` và `pins` được sync với server. Bookmark / locally-deleted
/// / selection / reply vẫn local-only — khi backend bổ sung sẽ chuyển sang
/// optimistic cache theo cùng pattern.
class ChatInteractionsState {
  const ChatInteractionsState({
    this.messageReactions = const {},
    this.pins = const {},
    this.bookmarkedIds = const {},
    this.locallyDeletedIds = const {},
    this.selectionMode = false,
    this.selectedIds = const {},
    this.replyToId,
  });

  /// messageId → (userId → emoji). Một user chỉ có 1 emoji trên mỗi message.
  final Map<String, Map<String, String>> messageReactions;

  /// messageId → metadata pin (pinnedBy/pinnedAt). Pin là shared cho conversation.
  final Map<String, PinEntry> pins;
  final Set<String> bookmarkedIds;
  final Set<String> locallyDeletedIds;
  final bool selectionMode;
  final Set<String> selectedIds;
  final String? replyToId;

  /// Emoji của riêng `userId` trên `messageId` (null nếu chưa react).
  String? reactionOf(String messageId, String userId) =>
      messageReactions[messageId]?[userId];

  /// Tất cả emoji (đã dedupe, giữ thứ tự xuất hiện) trên một message — để hiển
  /// thị badge reactions tổng hợp dưới bubble.
  List<String> emojisOf(String messageId) {
    final m = messageReactions[messageId];
    if (m == null || m.isEmpty) return const [];
    final seen = <String>{};
    final out = <String>[];
    for (final e in m.values) {
      if (seen.add(e)) out.add(e);
    }
    return out;
  }

  int countOf(String messageId) => messageReactions[messageId]?.length ?? 0;

  bool isPinned(String messageId) => pins.containsKey(messageId);

  /// Trả về list messageId đang ghim, sort theo `pinnedAt` giảm dần
  /// (tin mới ghim đứng đầu — đúng style Zalo).
  List<String> pinnedIdsByRecency() {
    final ids = pins.keys.toList()
      ..sort((a, b) => pins[b]!.pinnedAt.compareTo(pins[a]!.pinnedAt));
    return ids;
  }

  ChatInteractionsState copyWith({
    Map<String, Map<String, String>>? messageReactions,
    Map<String, PinEntry>? pins,
    Set<String>? bookmarkedIds,
    Set<String>? locallyDeletedIds,
    bool? selectionMode,
    Set<String>? selectedIds,
    String? replyToId,
    bool clearReplyTo = false,
  }) {
    return ChatInteractionsState(
      messageReactions: messageReactions ?? this.messageReactions,
      pins: pins ?? this.pins,
      bookmarkedIds: bookmarkedIds ?? this.bookmarkedIds,
      locallyDeletedIds: locallyDeletedIds ?? this.locallyDeletedIds,
      selectionMode: selectionMode ?? this.selectionMode,
      selectedIds: selectedIds ?? this.selectedIds,
      replyToId: clearReplyTo ? null : (replyToId ?? this.replyToId),
    );
  }
}

class ChatInteractionsNotifier extends StateNotifier<ChatInteractionsState> {
  ChatInteractionsNotifier(
    this._messageRepo,
    this._bookmarkRepo, [
    this._ref,
    this._channel,
  ]) : super(const ChatInteractionsState());

  final MessageRepository _messageRepo;
  final BookmarkRepository _bookmarkRepo;
  final Ref? _ref;

  /// Kênh Centrifugo của hội thoại đang mở (`chat:dm:…` / `chat:room:…`).
  final String? _channel;

  /// Khoá cache của hội thoại đang thao tác (peerId với DM, id nhóm với nhóm).
  ///
  /// Suy tại thời điểm dùng chứ không chốt lúc khởi tạo: id người dùng đến bất
  /// đồng bộ, mà `watch` nó trong provider sẽ khiến notifier bị dựng lại giữa
  /// chừng và mọi tham chiếu đang giữ (menu ngữ cảnh, thanh chọn nhiều) trở
  /// thành bản đã dispose. `read` không tạo phụ thuộc nên notifier sống ổn định
  /// suốt phiên mở hội thoại.
  String? get _chatId {
    final channel = _channel;
    if (channel == null || channel.isEmpty) return null;
    return chatIdFromChannel(channel, _ref?.read(myUserIdProvider).valueOrNull);
  }

  /// Nạp một loạt reactions của các message lấy từ history. Idempotent —
  /// gọi nhiều lần cùng dữ liệu không đổi state.
  void hydrateReactions(Iterable<ChatMessage> messages) {
    final next = <String, Map<String, String>>{...state.messageReactions};
    for (final m in messages) {
      if (m.reactions.isEmpty) {
        next.remove(m.id);
        continue;
      }
      next[m.id] = {for (final r in m.reactions) r.userId: r.emoji};
    }
    state = state.copyWith(messageReactions: next);
  }

  /// Nạp pins từ endpoint list. Replace toàn bộ map — tin không còn trong
  /// response = đã bị unpin server-side.
  void hydratePins(Iterable<PinnedMessage> pins) {
    final next = <String, PinEntry>{};
    for (final p in pins) {
      next[p.message.id] = PinEntry(pinnedBy: p.pinnedBy, pinnedAt: p.pinnedAt);
    }
    state = state.copyWith(pins: next);
  }

  /// Áp dụng một sự kiện reaction (từ realtime hoặc response API) cho 1 user/1 msg.
  void applyServerReaction({
    required String messageId,
    required String userId,
    required String? emoji,
  }) {
    state = _withReaction(
      base: state.messageReactions,
      messageId: messageId,
      userId: userId,
      emoji: emoji,
    );
  }

  /// Áp dụng pin event từ realtime hoặc response API.
  void applyServerPin({
    required String messageId,
    required bool pinned,
    String? pinnedBy,
    int? pinnedAt,
  }) {
    final next = <String, PinEntry>{...state.pins};
    if (pinned && pinnedBy != null && pinnedAt != null) {
      next[messageId] = PinEntry(pinnedBy: pinnedBy, pinnedAt: pinnedAt);
    } else {
      next.remove(messageId);
    }
    state = state.copyWith(pins: next);
  }

  /// Toggle reaction của chính user hiện tại: tap cùng emoji 2 lần → bỏ;
  /// tap emoji khác → đổi. Optimistic — UI đổi ngay, nếu API lỗi thì rollback.
  Future<void> toggleMyReaction({
    required String messageId,
    required String myUserId,
    required String emoji,
  }) async {
    final current = state.messageReactions[messageId]?[myUserId];
    final target = current == emoji ? null : emoji;

    final previous = state.messageReactions;
    state = _withReaction(
      base: previous,
      messageId: messageId,
      userId: myUserId,
      emoji: target,
    );

    try {
      final snapshot = await _messageRepo.setReaction(messageId, target);
      final next = <String, Map<String, String>>{...state.messageReactions};
      if (snapshot.isEmpty) {
        next.remove(messageId);
      } else {
        next[messageId] = {for (final r in snapshot) r.userId: r.emoji};
      }
      state = state.copyWith(messageReactions: next);
    } catch (e, st) {
      developer.log(
        'setReaction thất bại — rollback',
        name: 'chat_interactions',
        error: e,
        stackTrace: st,
      );
      state = state.copyWith(messageReactions: previous);
      rethrow;
    }
  }

  /// Toggle pin của một message. Optimistic: UI cập nhật ngay, rollback nếu lỗi.
  /// Trả về `true` nếu message kết thúc ở trạng thái pinned, `false` nếu unpinned.
  Future<bool> togglePin({
    required String messageId,
    required String myUserId,
  }) async {
    final currentlyPinned = state.pins.containsKey(messageId);
    final target = !currentlyPinned;

    final previous = state.pins;
    final optimistic = <String, PinEntry>{...previous};
    if (target) {
      optimistic[messageId] = PinEntry(
        pinnedBy: myUserId,
        pinnedAt: DateTime.now().millisecondsSinceEpoch,
      );
    } else {
      optimistic.remove(messageId);
    }
    state = state.copyWith(pins: optimistic);

    try {
      final result = await _messageRepo.setPin(messageId, target);
      final next = <String, PinEntry>{...state.pins};
      if (result.pinned && result.pinnedBy != null && result.pinnedAt != null) {
        next[messageId] = PinEntry(
          pinnedBy: result.pinnedBy!,
          pinnedAt: result.pinnedAt!,
        );
      } else {
        next.remove(messageId);
      }
      state = state.copyWith(pins: next);
      return result.pinned;
    } catch (e, st) {
      developer.log(
        'setPin thất bại — rollback',
        name: 'chat_interactions',
        error: e,
        stackTrace: st,
      );
      state = state.copyWith(pins: previous);
      rethrow;
    }
  }

  ChatInteractionsState _withReaction({
    required Map<String, Map<String, String>> base,
    required String messageId,
    required String userId,
    required String? emoji,
  }) {
    final next = <String, Map<String, String>>{...base};
    final perUser = <String, String>{...?next[messageId]};
    if (emoji == null || emoji.isEmpty) {
      perUser.remove(userId);
    } else {
      perUser[userId] = emoji;
    }
    if (perUser.isEmpty) {
      next.remove(messageId);
    } else {
      next[messageId] = perUser;
    }
    return state.copyWith(messageReactions: next);
  }

  /// US5 — Toggle bookmark, optimistic + rollback (giống pattern Pin/Reaction).
  /// Server-side là idempotent: PUT true 2 lần OK. Vượt limit 1000 → throw
  /// 409 BOOKMARK_LIMIT_REACHED, caller hiển thị toast gợi ý dọn bớt.
  Future<void> toggleBookmark(String messageId) async {
    final previous = state.bookmarkedIds;
    final next = {...previous};
    final isAdding = next.add(messageId); // true nếu chưa có → đang thêm
    if (!isAdding) next.remove(messageId);
    state = state.copyWith(bookmarkedIds: next);

    try {
      await _bookmarkRepo.setBookmark(messageId, isAdding);
      _ref?.invalidate(bookmarksProvider);
    } catch (e, st) {
      developer.log(
        'setBookmark thất bại — rollback',
        name: 'chat_interactions',
        error: e,
        stackTrace: st,
      );
      state = state.copyWith(bookmarkedIds: previous);
      rethrow;
    }
  }

  /// US5 — Hydrate bookmarkedIds từ history payload. Mỗi `ChatMessage` có
  /// flag `isBookmarked`; merge vào state để bubble + banner hiển thị đúng
  /// ngay khi load history (không phải fetch riêng).
  void hydrateBookmarks(Iterable<ChatMessage> messages) {
    final next = {...state.bookmarkedIds};
    for (final m in messages) {
      if (m.isBookmarked) {
        next.add(m.id);
      } else {
        next.remove(m.id);
      }
    }
    state = state.copyWith(bookmarkedIds: next);
  }

  /// Ẩn tin nhắn ở phía mình (không gọi server). Đồng thời gỡ khỏi mọi state
  /// khác (bookmark / select / reply) để không bị mồ côi. Pin vẫn giữ vì là
  /// shared cho conversation — nếu muốn cũng gỡ thì gọi `togglePin` riêng.
  /// US3 — Ẩn tin ở phía caller, persist server-side. Optimistic update:
  /// thêm vào `locallyDeletedIds` ngay → UI ẩn; gọi API; nếu fail → rollback.
  /// Cũng cascade: xoá bookmark local, gỡ pending reply, gỡ khỏi selection.
  Future<void> deleteForMe(String messageId) async {
    final previous = state;
    state = state.copyWith(
      locallyDeletedIds: {...state.locallyDeletedIds, messageId},
      bookmarkedIds: state.bookmarkedIds.where((id) => id != messageId).toSet(),
      selectedIds: state.selectedIds.where((id) => id != messageId).toSet(),
      replyToId: state.replyToId == messageId ? null : state.replyToId,
      clearReplyTo: state.replyToId == messageId,
    );
    try {
      await _messageRepo.hideForMe(messageId, chatId: _chatId);
      _ref?.invalidate(bookmarksProvider);
    } catch (e, st) {
      developer.log(
        'hideForMe thất bại — rollback',
        name: 'chat_interactions',
        error: e,
        stackTrace: st,
      );
      // Người dùng có thể đã rời màn chat trong lúc chờ mạng — notifier
      // autoDispose khi đó đã chết, chạm vào `state` sẽ ném Bad state.
      if (mounted) state = previous;
      rethrow;
    }
  }

  /// Hoàn tác "xoá ở phía tôi" cho [messageIds] — dùng cho nút Hoàn tác trên
  /// toast ngay sau khi xoá. Bookmark cũ quay lại vì server chỉ ẩn chứ không
  /// xoá dấu đánh dấu. Lỗi → giữ nguyên trạng thái đã ẩn và ném tiếp.
  Future<void> undoDeleteForMe(Set<String> messageIds) async {
    if (messageIds.isEmpty) return;
    await _messageRepo.unhideForMe(messageIds.toList(growable: false));
    if (!mounted) return;
    state = state.copyWith(
      locallyDeletedIds: state.locallyDeletedIds
          .where((id) => !messageIds.contains(id))
          .toSet(),
    );
    _ref?.invalidate(bookmarksProvider);
  }

  /// Áp trạng thái ẩn/hiện đến từ realtime (thiết bị khác của chính user).
  void applyServerHidden(Set<String> messageIds, {required bool hidden}) {
    if (messageIds.isEmpty || !mounted) return;
    state = state.copyWith(
      locallyDeletedIds: hidden
          ? {...state.locallyDeletedIds, ...messageIds}
          : state.locallyDeletedIds
                .where((id) => !messageIds.contains(id))
                .toSet(),
    );
  }

  void enterSelection(String firstId) {
    state = state.copyWith(selectionMode: true, selectedIds: {firstId});
  }

  void toggleSelected(String messageId) {
    if (!state.selectionMode) {
      enterSelection(messageId);
      return;
    }
    final next = {...state.selectedIds};
    if (!next.add(messageId)) next.remove(messageId);
    if (next.isEmpty) {
      exitSelection();
    } else {
      state = state.copyWith(selectedIds: next);
    }
  }

  void exitSelection() {
    state = state.copyWith(selectionMode: false, selectedIds: const {});
  }

  /// US3 — Batch ẩn các tin đang chọn ở phía mình, persist server-side.
  /// Atomic: nếu server fail thì rollback toàn bộ. Sau thành công thoát selection.
  Future<int> deleteSelectedForMe() async {
    final ids = state.selectedIds.toList(growable: false);
    if (ids.isEmpty) return 0;
    final previous = state;
    state = state.copyWith(
      locallyDeletedIds: {...state.locallyDeletedIds, ...state.selectedIds},
      bookmarkedIds: state.bookmarkedIds.difference(state.selectedIds),
      selectionMode: false,
      selectedIds: const {},
      replyToId: state.selectedIds.contains(state.replyToId)
          ? null
          : state.replyToId,
      clearReplyTo: state.selectedIds.contains(state.replyToId),
    );
    try {
      final res = await _messageRepo.hideForMeBatch(ids, chatId: _chatId);
      _ref?.invalidate(bookmarksProvider);
      return res;
    } catch (e, st) {
      developer.log(
        'hideForMeBatch thất bại — rollback',
        name: 'chat_interactions',
        error: e,
        stackTrace: st,
      );
      if (mounted) state = previous;
      rethrow;
    }
  }

  /// Feature 003 — Thu hồi hàng loạt các tin đang chọn (chỉ dùng khi caller là
  /// sender của TẤT CẢ tin — UI đã disable nút nếu không thoả). Atomic server-side:
  /// nếu fail thì giữ nguyên selection để user thử lại. Thành công thì thoát
  /// selection; realtime `message.recalled` cập nhật từng bubble như recall đơn.
  /// Trả số tin đã thu hồi.
  Future<int> recallSelected() async {
    final ids = state.selectedIds.toList(growable: false);
    if (ids.isEmpty) return 0;
    try {
      final count = await _messageRepo.recallBatch(ids);
      if (!mounted) return count;
      final clearReply =
          state.replyToId != null &&
          state.selectedIds.contains(state.replyToId);
      state = state.copyWith(
        selectionMode: false,
        selectedIds: const {},
        replyToId: clearReply ? null : state.replyToId,
        clearReplyTo: clearReply,
      );
      return count;
    } catch (e, st) {
      developer.log(
        'recallBatch thất bại',
        name: 'chat_interactions',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  void startReply(String messageId) {
    state = state.copyWith(replyToId: messageId);
  }

  void cancelReply() {
    state = state.copyWith(clearReplyTo: true);
  }

  /// Feature 003 — Thu hồi tin của chính mình (US2). Idempotent server-side;
  /// client gọi 1 lần, server publish `message.recalled` realtime → handler
  /// trong chat_screen sẽ cập nhật bubble bằng cách replace message trong list
  /// với `isRecalled=true`. Đồng thời gỡ pending reply nếu đang trỏ tới tin này.
  Future<void> recall(String messageId) async {
    try {
      await _messageRepo.recallMessage(messageId);
      if (!mounted) return;
      // Nếu đang reply tới tin vừa recall → tự cancel để composer không gửi
      // với reply ref invalid.
      if (state.replyToId == messageId) {
        state = state.copyWith(clearReplyTo: true);
      }
    } catch (e, st) {
      developer.log(
        'recallMessage thất bại',
        name: 'chat_interactions',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }
}

/// Provider family theo `channel` của hội thoại — mỗi conv có 1 notifier riêng,
/// không lẫn state giữa các DM khi user mở nhiều tab/conversation.
final chatInteractionsProvider = StateNotifierProvider.autoDispose
    .family<ChatInteractionsNotifier, ChatInteractionsState, String>(
      (ref, channel) => ChatInteractionsNotifier(
        ref.watch(messageRepositoryProvider),
        ref.watch(bookmarkRepositoryProvider),
        ref,
        // Truyền tên kênh (hằng theo family key), KHÔNG watch thêm provider bất
        // đồng bộ nào ở đây: mỗi lần dependency đổi là notifier bị dispose và
        // dựng lại, trong khi menu ngữ cảnh đang giữ tham chiếu tới bản cũ →
        // "Tried to use ChatInteractionsNotifier after dispose was called".
        channel,
      ),
    );
