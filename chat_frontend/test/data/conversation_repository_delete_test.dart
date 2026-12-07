import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/services/local_cache_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements ApiClient {}

class _MockLocalCache extends Mock implements LocalCacheService {}

/// "Xóa hội thoại" phải đi tới server chứ không chỉ ẩn trong máy — trước đây nó
/// chỉ thêm id vào tập hidden cục bộ nên hội thoại quay lại sau mỗi lần sync.
void main() {
  late _MockApiClient api;
  late _MockLocalCache cache;
  late ConversationRepository repo;

  setUpAll(() {
    registerFallbackValue(<ChatMessage>[]);
  });

  setUp(() {
    api = _MockApiClient();
    cache = _MockLocalCache();
    repo = ConversationRepository(api, cache);
    when(() => api.delete(any())).thenAnswer((_) async => null);
    when(() => cache.saveMessages(any(), any())).thenAnswer((_) async {});
  });

  group('deleteConversation', () {
    test('gọi DELETE /api/conversations/{id} đúng một lần', () async {
      await repo.deleteConversation(
        conversationId: 'c_abc123',
        chatCacheId: 'u_peer1',
      );

      verify(() => api.delete('/api/conversations/c_abc123')).called(1);
    });

    test('dọn cache tin nhắn cục bộ theo khóa cache của hội thoại', () async {
      // given / when — DM nên khóa cache là peerId, không phải conversationId
      await repo.deleteConversation(
        conversationId: 'c_abc123',
        chatCacheId: 'u_peer1',
      );

      // then — offline-first không được serve lại tin cũ sau khi xóa
      verify(() => cache.saveMessages('u_peer1', const [])).called(1);
    });

    test('lỗi mạng → ném ra cho caller và KHÔNG xóa cache', () async {
      when(() => api.delete(any())).thenThrow(Exception('network down'));

      await expectLater(
        repo.deleteConversation(
          conversationId: 'c_abc123',
          chatCacheId: 'u_peer1',
        ),
        throwsException,
      );
      verifyNever(() => cache.saveMessages(any(), any()));
    });
  });
}
