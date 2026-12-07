// Danh sách hội thoại nhận tin realtime.
//
// Trước đây listener toàn cục bỏ qua mọi tin "đã có trong cache" để khỏi đếm lại
// tin Centrifugo phát lại khi nối lại. Nhưng lịch sử tải qua REST cũng ghi vào
// cache đó, nên tin thật sự mới bị bỏ qua: khung chat có tin còn danh sách thì
// không. Giờ việc lọc tin phát lại dựa vào tin cuối đang hiển thị trong danh sách.

import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/features/chat/state/conversations_notifier.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _myId = 'u_me';
const _peerId = 'u_peer';
const _lastMessageTs = 1000;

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
  _FakeConversationRepository(this.conversations);

  final List<ConversationSummary> conversations;

  @override
  List<ConversationSummary> getCachedConversationsSync() => const [];

  @override
  Future<List<ConversationSummary>> syncConversationsDirect() async =>
      conversations;

  @override
  Future<Map<String, int>> getUnreadSync() async => const {};

  @override
  Future<void> saveConversations(List<ConversationSummary> items) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} chưa được stub');
}

ConversationSummary _dmWithUnread(int unreadCount) => ConversationSummary(
  conversationId: 'c_dm',
  peer: const UserSummary(id: _peerId, username: _peerId, displayName: 'Bình'),
  lastMessage: const LastMessagePreview(
    id: 'm_last',
    text: 'tin cuối đang hiển thị',
    ts: _lastMessageTs,
    senderIsMe: false,
  ),
  unreadCount: unreadCount,
);

ChatMessage _message({
  required String id,
  required int ts,
  String from = _peerId,
  String text = 'tin mới',
}) => ChatMessage(id: id, from: from, to: _myId, text: text, ts: ts);

void main() {
  Future<ConversationSummary> conversationAfter(ChatMessage incoming) async {
    final container = ProviderContainer(
      overrides: [
        currentAccountIdProvider.overrideWithValue(_myId),
        authStorageProvider.overrideWithValue(_FakeAuthStorage()),
        conversationRepositoryProvider.overrideWithValue(
          _FakeConversationRepository([_dmWithUnread(2)]),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(conversationsProvider.future);

    container
        .read(conversationsProvider.notifier)
        .handleNewMessage(_peerId, incoming, _myId);
    return container.read(conversationsProvider).valueOrNull!.single;
  }

  group('handleNewMessage', () {
    test(
      'Tin mới của người khác → cập nhật dòng xem trước và +1 chưa đọc',
      () async {
        final conversation = await conversationAfter(
          _message(id: 'm_new', ts: _lastMessageTs + 1),
        );

        expect(conversation.lastMessage.id, 'm_new');
        expect(conversation.lastMessage.text, 'tin mới');
        expect(conversation.unreadCount, 3);
      },
    );

    test(
      'Centrifugo phát lại đúng tin cuối đang hiển thị → không tăng chưa đọc',
      () async {
        final conversation = await conversationAfter(
          _message(id: 'm_last', ts: _lastMessageTs),
        );

        expect(conversation.unreadCount, 2);
      },
    );

    test(
      'Centrifugo phát lại tin cũ hơn tin cuối → giữ nguyên dòng xem trước và số chưa đọc',
      () async {
        final conversation = await conversationAfter(
          _message(id: 'm_old', ts: _lastMessageTs - 1, text: 'tin cũ'),
        );

        expect(
          conversation.lastMessage.id,
          'm_last',
          reason: 'dòng xem trước không được lùi về một tin cũ hơn',
        );
        expect(conversation.unreadCount, 2);
      },
    );

    test(
      'Tin của chính mình gửi từ thiết bị khác → cập nhật dòng xem trước, không tăng chưa đọc',
      () async {
        final conversation = await conversationAfter(
          _message(
            id: 'm_mine',
            ts: _lastMessageTs + 1,
            from: _myId,
            text: 'gửi từ điện thoại',
          ),
        );

        expect(conversation.lastMessage.id, 'm_mine');
        expect(conversation.lastMessage.senderIsMe, isTrue);
        expect(conversation.unreadCount, 2);
      },
    );
  });
}
