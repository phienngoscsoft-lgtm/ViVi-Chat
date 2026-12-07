// Lượt nhắc lưu dạng `<@userId>`. Khung chat tự dịch để ra biệt danh người xem
// đặt, nhưng danh sách hội thoại không có danh sách thành viên trong tay — nó
// phải dùng `previewText` mà server đã dịch sẵn, nếu không dòng xem trước hiện
// nguyên chuỗi id thô.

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

ConversationSummary _dm() => const ConversationSummary(
  conversationId: 'c_dm',
  peer: UserSummary(id: _peerId, username: _peerId, displayName: 'Phượng'),
  lastMessage: LastMessagePreview(
    id: 'm_0',
    text: 'cũ',
    ts: 1,
    senderIsMe: false,
  ),
);

ChatMessage _incoming({required String text, String? previewText}) =>
    ChatMessage(
      id: 'm_1',
      from: _peerId,
      to: _myId,
      text: text,
      previewText: previewText,
      ts: 2,
    );

void main() {
  ProviderContainer containerWith() {
    final container = ProviderContainer(
      overrides: [
        currentAccountIdProvider.overrideWithValue(_myId),
        authStorageProvider.overrideWithValue(_FakeAuthStorage()),
        conversationRepositoryProvider.overrideWithValue(
          _FakeConversationRepository([_dm()]),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<ConversationSummary> previewAfter(ChatMessage msg) async {
    final container = containerWith();
    await container.read(conversationsProvider.future);
    container
        .read(conversationsProvider.notifier)
        .handleNewMessage('c_dm', msg, _myId);
    return container.read(conversationsProvider).valueOrNull!.single;
  }

  test(
    'Tin có nhắc tên → xem trước dùng bản đã dịch, không lộ <@userId>',
    () async {
      final conversation = await previewAfter(
        _incoming(
          text: '<@u_abc> có chuyện gì không nhỉ',
          previewText: '@Ngô Văn Phượng có chuyện gì không nhỉ',
        ),
      );

      expect(
        conversation.lastMessage.text,
        '@Ngô Văn Phượng có chuyện gì không nhỉ',
      );
    },
  );

  test(
    'Server cũ chưa gửi previewText → lùi về text gốc thay vì để trống',
    () async {
      final conversation = await previewAfter(_incoming(text: 'xin chào'));

      expect(conversation.lastMessage.text, 'xin chào');
    },
  );
}
