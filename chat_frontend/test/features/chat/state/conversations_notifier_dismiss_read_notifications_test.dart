// Đồng bộ push đa thiết bị — bước "dọn bù": silent push "đã đọc" từ máy khác là
// best-effort (máy có thể offline, FCM có thể gộp/bỏ push, iOS có thể không đánh
// thức app), nên mỗi lần app resume / có mạng lại phải đối chiếu số chưa đọc của
// server rồi gỡ thông báo của hội thoại đã đọc nơi khác.

import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/features/chat/state/conversations_notifier.dart';
import 'package:chat_frontend/services/notification_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/services/auth_storage.dart';

/// Ghi lại các lệnh gỡ thông báo thay vì gọi xuống plugin native.
class _RecordingNotificationService implements NotificationService {
  final List<String> cancelledChatIds = [];
  int cancelAllCount = 0;

  @override
  Future<void> cancelNotification(String chatId) async {
    cancelledChatIds.add(chatId);
  }

  @override
  Future<void> cancelAllNotifications() async {
    cancelAllCount++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
    'Test này chỉ dùng tới cancelNotification/cancelAllNotifications',
  );
}

class _FakeConversationRepository implements ConversationRepository {
  _FakeConversationRepository({
    required this.conversations,
    required this.unreadByConversationId,
  });

  final List<ConversationSummary> conversations;
  final Map<String, int> unreadByConversationId;

  @override
  List<ConversationSummary> getCachedConversationsSync() => const [];

  @override
  Future<List<ConversationSummary>> syncConversationsDirect() async =>
      conversations;

  @override
  Future<Map<String, int>> getUnreadSync() async => unreadByConversationId;

  @override
  Future<void> saveConversations(List<ConversationSummary> items) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} chưa được stub');
}

ConversationSummary _dmWith({required String peerId, required String id}) =>
    ConversationSummary(
      conversationId: id,
      peer: UserSummary(id: peerId, username: peerId, displayName: 'Peer'),
      lastMessage: const LastMessagePreview(
        id: 'm_1',
        text: 'xin chào',
        ts: 1,
        senderIsMe: false,
      ),
    );

ConversationSummary _roomWith({required String id}) => ConversationSummary(
  conversationId: id,
  type: 'room',
  name: 'Nhóm dự án',
  lastMessage: const LastMessagePreview(
    id: 'm_2',
    text: 'họp lúc 3h',
    ts: 2,
    senderIsMe: false,
  ),
);

void main() {
  late _RecordingNotificationService notificationService;

  ProviderContainer containerWith({
    required List<ConversationSummary> conversations,
    required Map<String, int> unreadByConversationId,
  }) {
    final container = ProviderContainer(
      overrides: [
        // Có người dùng đang đăng nhập — danh sách hội thoại chỉ dựng khi biết
        // chủ phiên.
        currentAccountIdProvider.overrideWithValue('u_me'),
        conversationRepositoryProvider.overrideWithValue(
          _FakeConversationRepository(
            conversations: conversations,
            unreadByConversationId: unreadByConversationId,
          ),
        ),
        notificationServiceProvider.overrideWithValue(notificationService),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() {
    notificationService = _RecordingNotificationService();
  });

  group(
    'syncUnreadCounts — dọn thông báo của hội thoại đã đọc ở thiết bị khác',
    () {
      test(
        'DM đã hết chưa đọc → gỡ thông báo theo id người đối diện, đúng khoá mà push tin nhắn đã vẽ',
        () async {
          // given — DM với peer u_peer, server báo đã đọc hết
          final container = containerWith(
            conversations: [_dmWith(peerId: 'u_peer', id: 'c_dm')],
            unreadByConversationId: {'c_dm': 0},
          );
          await container.read(conversationsProvider.future);

          // when
          await container
              .read(conversationsProvider.notifier)
              .syncUnreadCounts();

          // then — chatId của DM là peer id (xem ReadSyncPushHandler/MessagePushHandler)
          expect(
            notificationService.cancelledChatIds,
            contains('u_peer'),
            reason: 'DM phải gỡ theo peer id, không phải conversationId',
          );
          expect(notificationService.cancelledChatIds, isNot(contains('c_dm')));
        },
      );

      test('Nhóm đã hết chưa đọc → gỡ thông báo theo conversationId', () async {
        // given
        final container = containerWith(
          conversations: [_roomWith(id: 'c_room')],
          unreadByConversationId: {'c_room': 0},
        );
        await container.read(conversationsProvider.future);

        // when
        await container.read(conversationsProvider.notifier).syncUnreadCounts();

        // then
        expect(notificationService.cancelledChatIds, contains('c_room'));
      });

      test('Hội thoại còn tin chưa đọc → KHÔNG gỡ thông báo', () async {
        // given — một hội thoại đã đọc, một hội thoại còn 3 tin chưa đọc
        final container = containerWith(
          conversations: [
            _dmWith(peerId: 'u_da_doc', id: 'c_da_doc'),
            _roomWith(id: 'c_con_chua_doc'),
          ],
          unreadByConversationId: {'c_da_doc': 0, 'c_con_chua_doc': 3},
        );
        await container.read(conversationsProvider.future);

        // when
        await container.read(conversationsProvider.notifier).syncUnreadCounts();

        // then
        expect(notificationService.cancelledChatIds, ['u_da_doc']);
      });
    },
  );
}
