import 'package:chat_frontend/data/bookmark_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/models/bookmark_entry.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/forward_request.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/chat/state/chat_interactions_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/feature013_chat_repo_stubs.dart';

/// Widget/state test cho US3 — delete-for-me persist.
///
/// Verify hành vi của `ChatInteractionsNotifier.deleteForMe()` và
/// `deleteSelectedForMe()`:
///  - Optimistic: thêm vào locallyDeletedIds ngay
///  - Gọi API (single hoặc batch)
///  - Rollback nếu API throw
///  - Cascade: xoá bookmark local + gỡ pending reply
///  - Sau batch thành công: thoát selection mode
class _FakeChatRepo
    with Feature013ChatRepoStubs
    implements MessageRepository, BookmarkRepository {
  _FakeChatRepo({this.shouldFail = false});
  bool shouldFail;
  int hideSingleCalls = 0;
  int hideBatchCalls = 0;
  int unhideCalls = 0;
  String? lastHiddenId;
  List<String>? lastHiddenBatch;
  String? lastHideChatId;
  List<String>? lastUnhidden;

  @override
  Future<void> hideForMe(String messageId, {required String? chatId}) async {
    hideSingleCalls++;
    lastHiddenId = messageId;
    lastHideChatId = chatId;
    if (shouldFail) throw Exception('boom');
  }

  @override
  Future<int> hideForMeBatch(
    List<String> ids, {
    required String? chatId,
  }) async {
    hideBatchCalls++;
    lastHiddenBatch = ids;
    lastHideChatId = chatId;
    if (shouldFail) throw Exception('batch boom');
    return ids.length;
  }

  @override
  Future<int> unhideForMe(List<String> messageIds) async {
    unhideCalls++;
    lastUnhidden = messageIds;
    if (shouldFail) throw Exception('undo boom');
    return messageIds.length;
  }

  // Stub mọi method khác — không dùng trong test này.
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
  @override
  Future<List<ConversationSummary>> listConversations() async =>
      throw UnimplementedError();
  @override
  Future<DmHistoryPage> historyDm(
    String peerId, {
    int? limit,
    String? before,
    String? until,
  }) async => const DmHistoryPage(items: [], nextBefore: null, hasMore: false);
  @override
  Future<ChatMessage> sendDm(
    String peerId,
    String text, {
    String? clientId,
    String? replyToMessageId,
    Attachment? attachment,
    String? stickerId,
    ContactRef? contact,
    LocationRef? location,
    MessageTextFormat? format,
  }) async => throw UnimplementedError();
  @override
  Future<List<MessageReaction>> setReaction(
    String messageId,
    String? emoji,
  ) async => throw UnimplementedError();
  @override
  Future<PinState> setPin(String messageId, bool pinned) async =>
      throw UnimplementedError();
  @override
  Future<List<PinnedMessage>> listPinsDm(String peerId) async => const [];
  @override
  Future<RecallResult> recallMessage(String messageId) async =>
      throw UnimplementedError();

  @override
  Future<ForwardResponse> forward(ForwardRequest request) async =>
      throw UnimplementedError();

  @override
  Future<BookmarkState> setBookmark(String messageId, bool bookmarked) async =>
      BookmarkState(
        messageId: messageId,
        bookmarked: bookmarked,
        bookmarkedAt: bookmarked ? DateTime.now().millisecondsSinceEpoch : null,
      );

  @override
  Future<BookmarkListPage> listBookmarks({int? limit, int? before}) async =>
      throw UnimplementedError();
}

void main() {
  test(
    'deleteForMe optimistic: thêm vào locallyDeletedIds + gọi API single',
    () async {
      final repo = _FakeChatRepo();
      final notifier = ChatInteractionsNotifier(repo, repo);

      await notifier.deleteForMe('m_1');

      expect(notifier.state.locallyDeletedIds.contains('m_1'), isTrue);
      expect(repo.hideSingleCalls, 1);
      expect(repo.lastHiddenId, 'm_1');
    },
  );

  test('deleteForMe rollback khi API fail', () async {
    final repo = _FakeChatRepo(shouldFail: true);
    final notifier = ChatInteractionsNotifier(repo, repo);

    try {
      await notifier.deleteForMe('m_fail');
      fail('expected throw');
    } catch (_) {}

    expect(
      notifier.state.locallyDeletedIds.contains('m_fail'),
      isFalse,
      reason: 'rollback phải gỡ tin khỏi locallyDeletedIds',
    );
  });

  test(
    'deleteForMe cascade: xoá bookmark local cùng tin + gỡ reply pending',
    () async {
      final repo = _FakeChatRepo();
      final notifier = ChatInteractionsNotifier(repo, repo);

      // Seed local state: bookmark + reply pending tới m_x
      await notifier.toggleBookmark('m_x');
      notifier.startReply('m_x');
      expect(notifier.state.bookmarkedIds.contains('m_x'), isTrue);
      expect(notifier.state.replyToId, 'm_x');

      await notifier.deleteForMe('m_x');

      expect(notifier.state.bookmarkedIds.contains('m_x'), isFalse);
      expect(notifier.state.replyToId, isNull);
    },
  );

  test(
    'deleteSelectedForMe gọi batch endpoint, thoát selection sau khi xong',
    () async {
      final repo = _FakeChatRepo();
      final notifier = ChatInteractionsNotifier(repo, repo);

      notifier.enterSelection('m_a');
      notifier.toggleSelected('m_b');
      notifier.toggleSelected('m_c');
      expect(notifier.state.selectionMode, isTrue);
      expect(notifier.state.selectedIds.length, 3);

      final hidden = await notifier.deleteSelectedForMe();

      expect(hidden, 3);
      expect(repo.hideBatchCalls, 1);
      expect(repo.lastHiddenBatch!.toSet(), {'m_a', 'm_b', 'm_c'});
      expect(notifier.state.selectionMode, isFalse);
      expect(
        notifier.state.locallyDeletedIds.containsAll({'m_a', 'm_b', 'm_c'}),
        isTrue,
      );
    },
  );

  test('deleteSelectedForMe rollback nếu batch fail', () async {
    final repo = _FakeChatRepo(shouldFail: true);
    final notifier = ChatInteractionsNotifier(repo, repo);

    notifier.enterSelection('m_x');
    notifier.toggleSelected('m_y');

    try {
      await notifier.deleteSelectedForMe();
      fail('expected throw');
    } catch (_) {}

    expect(
      notifier.state.selectionMode,
      isTrue,
      reason: 'rollback phải giữ nguyên selection mode để user thử lại',
    );
    expect(notifier.state.locallyDeletedIds, isEmpty);
  });

  test(
    'deleteForMe truyền chatId xuống repository để dọn cache offline đúng hội thoại',
    () async {
      // Cache còn giữ tin đã ẩn thì lần mở lại màn chat sẽ dựng lại nó.
      final repo = _FakeChatRepo();
      final notifier = ChatInteractionsNotifier(
        repo,
        repo,
        null,
        'chat:room:c_room1',
      );

      await notifier.deleteForMe('m_x');

      expect(repo.lastHideChatId, 'c_room1');
    },
  );

  test(
    'undoDeleteForMe gọi API hoàn tác và bỏ tin khỏi danh sách đã ẩn',
    () async {
      final repo = _FakeChatRepo();
      final notifier = ChatInteractionsNotifier(
        repo,
        repo,
        null,
        'chat:room:c_room1',
      );
      await notifier.deleteForMe('m_x');
      expect(notifier.state.locallyDeletedIds, contains('m_x'));

      await notifier.undoDeleteForMe({'m_x'});

      expect(repo.unhideCalls, 1);
      expect(repo.lastUnhidden, ['m_x']);
      expect(notifier.state.locallyDeletedIds, isEmpty);
    },
  );

  test(
    'applyServerHidden áp trạng thái ẩn/hiện đến từ thiết bị khác',
    () async {
      final repo = _FakeChatRepo();
      final notifier = ChatInteractionsNotifier(repo, repo);

      notifier.applyServerHidden({'m_a', 'm_b'}, hidden: true);
      expect(notifier.state.locallyDeletedIds, {'m_a', 'm_b'});

      notifier.applyServerHidden({'m_a'}, hidden: false);
      expect(
        notifier.state.locallyDeletedIds,
        {'m_b'},
        reason: 'hoàn tác ở máy khác chỉ hiện lại đúng tin được nêu',
      );
    },
  );
}
