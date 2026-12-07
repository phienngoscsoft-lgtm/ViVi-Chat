// Làm nóng cache sau khi đồng bộ danh sách hội thoại (PERF-08).
//
// Danh sách được đồng bộ lại rất thường xuyên: sau mỗi tin gửi đi, mỗi lần mở
// lại app, khi đổi mạng… Trước đây LẦN NÀO cũng bắn thêm ~28 request làm nóng
// cache (tin nhắn, info, media, files, links của 5 hội thoại đầu + bookmark,
// lịch họp, nhiệm vụ) — đo trên backend dev, 84% tổng request đến từ đây.
// Giờ mỗi thứ chỉ được làm nóng lại sau một khoảng nghỉ.

import 'package:chat_frontend/data/bookmark_repository.dart';
import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/media_repository.dart';
import 'package:chat_frontend/data/meeting_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/room_repository.dart';
import 'package:chat_frontend/data/task_repository.dart';
import 'package:chat_frontend/features/chat/state/conversations_notifier.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _myId = 'u_me';

/// Đếm số lần mỗi phương thức repository được gọi. Mọi lời gọi đều "thất bại"
/// (noSuchMethod) — prefetch nuốt lỗi nên chỉ số lần gọi là quan trọng.
final _calls = <String, int>{};

void _record(Invocation invocation) {
  final name = invocation.memberName.toString();
  _calls[name] = (_calls[name] ?? 0) + 1;
}

int _callCount(String method) => _calls['Symbol("$method")'] ?? 0;

class _FakeAuthStorage implements AuthStorage {
  @override
  Future<String?> readUserId() async => _myId;
  @override
  String? get currentUserId => _myId;
  @override
  bool get isSessionLoaded => true;
  @override
  String? get currentToken => 'tok_test';
  @override
  Future<void> ensureSessionLoaded() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} chưa được stub');
}

class _FakeConversationRepository implements ConversationRepository {
  @override
  List<ConversationSummary> getCachedConversationsSync() => const [];

  @override
  Future<List<ConversationSummary>> syncConversationsDirect() async => [
    const ConversationSummary(
      conversationId: 'c_dm',
      peer: UserSummary(id: 'u_peer', username: 'u_peer', displayName: 'Bình'),
      lastMessage: LastMessagePreview(
        id: 'm_last',
        text: 'chào',
        ts: 1000,
        senderIsMe: false,
      ),
    ),
  ];

  @override
  Future<void> saveConversations(List<ConversationSummary> items) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) {
    _record(invocation);
    throw UnimplementedError();
  }
}

class _CountingBookmarkRepository implements BookmarkRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    _record(invocation);
    throw UnimplementedError();
  }
}

class _CountingMeetingRepository implements MeetingRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    _record(invocation);
    throw UnimplementedError();
  }
}

class _CountingTaskRepository implements TaskRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    _record(invocation);
    throw UnimplementedError();
  }
}

class _CountingRoomRepository implements RoomRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    _record(invocation);
    throw UnimplementedError();
  }
}

class _CountingMediaRepository implements MediaRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    _record(invocation);
    throw UnimplementedError();
  }
}

class _CountingMessageRepository implements MessageRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    _record(invocation);
    throw UnimplementedError();
  }
}

void main() {
  setUp(_calls.clear);

  Future<ProviderContainer> signedInContainer() async {
    final container = ProviderContainer(
      overrides: [
        currentAccountIdProvider.overrideWithValue(_myId),
        authStorageProvider.overrideWithValue(_FakeAuthStorage()),
        conversationRepositoryProvider.overrideWithValue(
          _FakeConversationRepository(),
        ),
        bookmarkRepositoryProvider.overrideWithValue(
          _CountingBookmarkRepository(),
        ),
        meetingRepositoryProvider.overrideWithValue(
          _CountingMeetingRepository(),
        ),
        taskRepositoryProvider.overrideWithValue(_CountingTaskRepository()),
        roomRepositoryProvider.overrideWithValue(_CountingRoomRepository()),
        mediaRepositoryProvider.overrideWithValue(_CountingMediaRepository()),
        messageRepositoryProvider.overrideWithValue(
          _CountingMessageRepository(),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(conversationsProvider.future);
    return container;
  }

  Future<void> syncAndLetPrefetchRun(ProviderContainer container) async {
    await container
        .read(conversationsProvider.notifier)
        .triggerBackgroundSync();
    await pumpEventQueue();
  }

  test(
    'Đồng bộ lần đầu → làm nóng cache hội thoại đầu danh sách và dữ liệu công việc',
    () async {
      final container = await signedInContainer();

      await syncAndLetPrefetchRun(container);

      expect(_callCount('getConversationInfoByPeer'), 1);
      expect(_callCount('listBookmarks'), 1);
      expect(_callCount('getMyMeetings'), 1);
    },
  );

  test(
    'Đồng bộ lại ngay sau đó (vd vừa gửi tin) → KHÔNG làm nóng lại lần nữa',
    () async {
      final container = await signedInContainer();
      await syncAndLetPrefetchRun(container);

      await syncAndLetPrefetchRun(container);
      await syncAndLetPrefetchRun(container);

      expect(
        _callCount('getConversationInfoByPeer'),
        1,
        reason: 'mỗi lần đồng bộ từng bắn lại ~28 request prefetch',
      );
      expect(_callCount('listBookmarks'), 1);
      expect(_callCount('getMyTasks'), 1);
    },
  );
}
