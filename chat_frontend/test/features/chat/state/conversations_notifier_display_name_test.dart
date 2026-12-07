// Đồng bộ tên hiển thị — khi một người đổi tên, danh sách hội thoại phải sửa
// tại chỗ VÀ ghi lại cache đĩa. Cache chính là chỗ giữ tên cũ khi mở lại app,
// nên nếu chỉ sửa trong bộ nhớ thì tắt app đi là tên cũ quay lại.

import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/features/chat/state/conversations_notifier.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ghi cache chỉ chạy khi phiên đăng nhập còn khớp chủ sở hữu danh sách — xem
/// `_flushPendingSave`.
class _FakeAuthStorage implements AuthStorage {
  @override
  Future<String?> readUserId() async => 'u_me';

  @override
  String? get currentUserId => 'u_me';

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

  /// Lần ghi cache gần nhất — bằng chứng tên mới sống sót qua lần mở app sau.
  List<ConversationSummary>? lastSaved;

  @override
  List<ConversationSummary> getCachedConversationsSync() => const [];

  @override
  Future<List<ConversationSummary>> syncConversationsDirect() async =>
      conversations;

  @override
  Future<Map<String, int>> getUnreadSync() async => const {};

  @override
  Future<void> saveConversations(List<ConversationSummary> items) async {
    lastSaved = items;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} chưa được stub');
}

ConversationSummary _dmWith({
  required String peerId,
  required String peerName,
  required String id,
  bool lastMessageFromMe = false,
}) => ConversationSummary(
  conversationId: id,
  peer: UserSummary(id: peerId, username: peerId, displayName: peerName),
  lastMessageSenderDisplayName: lastMessageFromMe ? 'Tôi' : peerName,
  lastMessage: LastMessagePreview(
    id: 'm_1',
    text: 'xin chào',
    ts: 1,
    senderIsMe: lastMessageFromMe,
  ),
);

void main() {
  late _FakeConversationRepository repository;

  ProviderContainer containerWith(List<ConversationSummary> conversations) {
    repository = _FakeConversationRepository(conversations);
    final container = ProviderContainer(
      overrides: [
        currentAccountIdProvider.overrideWithValue('u_me'),
        authStorageProvider.overrideWithValue(_FakeAuthStorage()),
        conversationRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('handleDisplayNameUpdated — một người vừa đổi tên hiển thị', () {
    test('DM với người đó → tên trong danh sách đổi ngay', () async {
      // given
      final container = containerWith([
        _dmWith(peerId: 'u_peer', peerName: 'Tên cũ', id: 'c_dm'),
      ]);
      await container.read(conversationsProvider.future);

      // when
      container
          .read(conversationsProvider.notifier)
          .handleDisplayNameUpdated('u_peer', 'Tên mới');

      // then
      final list = container.read(conversationsProvider).valueOrNull!;
      expect(list.single.peer!.displayName, 'Tên mới');
    });

    test(
      'Tên mới được ghi vào cache đĩa, không chỉ sửa trong bộ nhớ',
      () async {
        final container = containerWith([
          _dmWith(peerId: 'u_peer', peerName: 'Tên cũ', id: 'c_dm'),
        ]);
        await container.read(conversationsProvider.future);
        repository.lastSaved = null;

        container
            .read(conversationsProvider.notifier)
            .handleDisplayNameUpdated('u_peer', 'Tên mới');
        // Ghi cache có debounce — chờ qua cửa sổ gộp.
        await Future<void>.delayed(const Duration(seconds: 2));

        expect(
          repository.lastSaved?.single.peer?.displayName,
          'Tên mới',
          reason: 'mở lại app phải thấy tên mới chứ không phải tên đã cache',
        );
      },
    );

    test(
      'Người đó là người gửi tin cuối → dòng preview cũng đổi tên',
      () async {
        final container = containerWith([
          _dmWith(peerId: 'u_peer', peerName: 'Tên cũ', id: 'c_dm'),
        ]);
        await container.read(conversationsProvider.future);

        container
            .read(conversationsProvider.notifier)
            .handleDisplayNameUpdated('u_peer', 'Tên mới');

        expect(
          container
              .read(conversationsProvider)
              .valueOrNull!
              .single
              .lastMessageSenderDisplayName,
          'Tên mới',
        );
      },
    );

    test('Tin cuối do chính mình gửi → không đụng nhãn người gửi', () async {
      final container = containerWith([
        _dmWith(
          peerId: 'u_peer',
          peerName: 'Tên cũ',
          id: 'c_dm',
          lastMessageFromMe: true,
        ),
      ]);
      await container.read(conversationsProvider.future);

      container
          .read(conversationsProvider.notifier)
          .handleDisplayNameUpdated('u_peer', 'Tên mới');

      final conversation = container
          .read(conversationsProvider)
          .valueOrNull!
          .single;
      expect(conversation.peer!.displayName, 'Tên mới');
      expect(conversation.lastMessageSenderDisplayName, 'Tôi');
    });

    test(
      'Không hội thoại nào liên quan → giữ nguyên, không ghi cache thừa',
      () async {
        final container = containerWith([
          _dmWith(peerId: 'u_other', peerName: 'Người khác', id: 'c_dm'),
        ]);
        await container.read(conversationsProvider.future);
        repository.lastSaved = null;

        container
            .read(conversationsProvider.notifier)
            .handleDisplayNameUpdated('u_peer', 'Tên mới');
        await Future<void>.delayed(const Duration(seconds: 2));

        expect(
          container
              .read(conversationsProvider)
              .valueOrNull!
              .single
              .peer!
              .displayName,
          'Người khác',
        );
        expect(repository.lastSaved, isNull);
      },
    );
  });
}
