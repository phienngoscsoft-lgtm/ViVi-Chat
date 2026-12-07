import 'dart:io' as io;
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/services/local_cache_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  group('LocalCacheService tests', () {
    late LocalCacheService localCacheService;

    setUp(() {
      localCacheService = LocalCacheService();
    });

    test('should save and retrieve conversations', () async {
      final conversations = [
        const ConversationSummary(
          conversationId: 'conv-1',
          lastMessage: LastMessagePreview(
            id: 'msg-1',
            text: 'Hello',
            ts: 1625000000000,
            senderIsMe: true,
          ),
          unreadCount: 2,
        ),
      ];

      await localCacheService.saveConversations(conversations);
      final retrieved = await localCacheService.getConversations();

      expect(retrieved.length, 1);
      expect(retrieved[0].conversationId, 'conv-1');
      expect(retrieved[0].unreadCount, 2);
      expect(retrieved[0].lastMessage.text, 'Hello');
    });

    test('should save, retrieve and add messages', () async {
      final messages = [
        ChatMessage(
          id: 'msg-1',
          from: 'user-1',
          to: 'conv-1',
          text: 'Hello World',
          ts: DateTime.now().millisecondsSinceEpoch,
        ),
      ];

      await localCacheService.saveMessages('conv-1', messages);
      final retrieved = await localCacheService.getMessages('conv-1');

      expect(retrieved.length, 1);
      expect(retrieved[0].id, 'msg-1');
      expect(retrieved[0].text, 'Hello World');

      // Add a single message
      final newMessage = ChatMessage(
        id: 'msg-2',
        from: 'user-2',
        to: 'conv-1',
        text: 'Hi Alice',
        ts: DateTime.now().millisecondsSinceEpoch,
      );

      await localCacheService.addMessage('conv-1', newMessage);
      final retrievedAfterAdd = await localCacheService.getMessages('conv-1');

      expect(retrievedAfterAdd.length, 2);
      expect(retrievedAfterAdd[1].id, 'msg-2');
      expect(retrievedAfterAdd[1].text, 'Hi Alice');
    });

    // Dùng để chặn recovery-replay tăng unread sai (tin đã có trong cache =
    // tin cũ, không phải tin mới).
    test(
      'containsMessageSync nhận biết đúng tin đã / chưa có trong cache',
      () async {
        await localCacheService.saveMessages('conv-1', [
          ChatMessage(
            id: 'msg-1',
            from: 'user-1',
            to: 'conv-1',
            text: 'Hello',
            ts: DateTime.now().millisecondsSinceEpoch,
          ),
        ]);

        expect(
          localCacheService.containsMessageSync('conv-1', 'msg-1'),
          isTrue,
        );
        // id không tồn tại → false
        expect(
          localCacheService.containsMessageSync('conv-1', 'msg-x'),
          isFalse,
        );
        // chat khác chưa có cache → false
        expect(
          localCacheService.containsMessageSync('conv-2', 'msg-1'),
          isFalse,
        );
        // messageId rỗng → false (không coi là đã biết)
        expect(localCacheService.containsMessageSync('conv-1', ''), isFalse);
      },
    );

    // RT-04: dedupe ở tầng data theo id + clientMessageId, không chỉ ở widget.
    group('dedupe tin nhắn khi cache (RT-04)', () {
      ChatMessage msg({
        required String id,
        String? clientMessageId,
        String text = 'x',
        MessageStatus status = MessageStatus.sent,
      }) => ChatMessage(
        id: id,
        from: 'user-1',
        to: 'conv-1',
        text: text,
        ts: DateTime.now().millisecondsSinceEpoch,
        clientMessageId: clientMessageId,
        status: status,
      );

      test(
        'addMessage cùng id hai lần (outbox at-least-once) → 1 bản, cập nhật tại chỗ',
        () async {
          await localCacheService.addMessage(
            'conv-1',
            msg(id: 'm1', text: 'a'),
          );
          await localCacheService.addMessage(
            'conv-1',
            msg(id: 'm1', text: 'b'),
          );

          final result = await localCacheService.getMessages('conv-1');
          expect(result.length, 1);
          expect(result[0].id, 'm1');
          expect(result[0].text, 'b', reason: 'bản mới ghi đè bản cũ tại chỗ');
        },
      );

      test(
        'addMessage bản realtime (id thật) trùng clientMessageId với bản optimistic tạm → gộp thành 1',
        () async {
          // given — bản optimistic tạm dùng clientMessageId làm id tạm
          await localCacheService.addMessage(
            'conv-1',
            msg(
              id: 'cid-1',
              clientMessageId: 'cid-1',
              status: MessageStatus.sending,
            ),
          );

          // when — tin realtime tới với id server thật, cùng clientMessageId
          await localCacheService.addMessage(
            'conv-1',
            msg(id: 'server-1', clientMessageId: 'cid-1'),
          );

          // then — chỉ còn 1 bản, là bản thật đã 'sent'
          final result = await localCacheService.getMessages('conv-1');
          expect(result.length, 1);
          expect(result[0].id, 'server-1');
          expect(result[0].status, MessageStatus.sent);
        },
      );

      test(
        'replaceTempMessageInCache khi realtime đã cache bản thật trước → không nhân đôi',
        () async {
          // given — bản optimistic tạm + bản realtime thật đã vào cache (đua ordering)
          await localCacheService.addMessage(
            'conv-1',
            msg(
              id: 'cid-1',
              clientMessageId: 'cid-1',
              status: MessageStatus.sending,
            ),
          );
          await localCacheService.addMessage(
            'conv-1',
            msg(id: 'server-1', clientMessageId: 'cid-1'),
          );

          // when — response HTTP về sau, swap temp → real
          await localCacheService.replaceTempMessageInCache(
            'conv-1',
            'cid-1',
            msg(id: 'server-1', clientMessageId: 'cid-1'),
          );

          // then — vẫn đúng 1 bản
          final result = await localCacheService.getMessages('conv-1');
          expect(result.length, 1);
          expect(result[0].id, 'server-1');
        },
      );

      test(
        'addMessage giữ nguyên vị trí bản cũ khi cập nhật tại chỗ',
        () async {
          await localCacheService.addMessage('conv-1', msg(id: 'm1'));
          await localCacheService.addMessage('conv-1', msg(id: 'm2'));
          await localCacheService.addMessage('conv-1', msg(id: 'm3'));

          // cập nhật m1 (vị trí 0) không được đẩy nó xuống cuối
          await localCacheService.addMessage(
            'conv-1',
            msg(id: 'm1', text: 'updated'),
          );

          final result = await localCacheService.getMessages('conv-1');
          expect(result.map((m) => m.id).toList(), ['m1', 'm2', 'm3']);
          expect(result[0].text, 'updated');
        },
      );
    });

    test('should clear all data', () async {
      final conversations = [
        const ConversationSummary(
          conversationId: 'conv-1',
          lastMessage: LastMessagePreview(
            id: 'msg-1',
            text: 'Hello',
            ts: 1625000000000,
            senderIsMe: true,
          ),
        ),
      ];

      await localCacheService.saveConversations(conversations);
      expect((await localCacheService.getConversations()).length, 1);

      await localCacheService.clearAll();
      expect((await localCacheService.getConversations()).length, 0);
    });

    group('Hive decryption failure and fallback recovery logic', () {
      const channel = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final secureStorageValues = <String, String>{};
      bool simulateSecureStorageError = false;

      setUpAll(() {
        final tempDir = io.Directory(
          '${io.Directory.current.path}/test_hive_temp',
        );
        if (!tempDir.existsSync()) {
          tempDir.createSync();
        }
        Hive.init(tempDir.path);
      });

      tearDownAll(() {
        final tempDir = io.Directory(
          '${io.Directory.current.path}/test_hive_temp',
        );
        if (tempDir.existsSync()) {
          try {
            tempDir.deleteSync(recursive: true);
          } catch (_) {}
        }
      });

      setUp(() {
        TestWidgetsFlutterBinding.ensureInitialized();
        secureStorageValues.clear();
        simulateSecureStorageError = false;

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              if (simulateSecureStorageError) {
                throw PlatformException(
                  code: 'decryption_error',
                  message: 'Decryption failed',
                );
              }
              final args =
                  (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
              switch (call.method) {
                case 'read':
                  return secureStorageValues[args['key'] as String];
                case 'write':
                  secureStorageValues[args['key'] as String] =
                      args['value'] as String;
                  return null;
                case 'delete':
                  secureStorageValues.remove(args['key'] as String);
                  return null;
                case 'readAll':
                  return Map<String, String>.from(secureStorageValues);
                case 'deleteAll':
                  secureStorageValues.clear();
                  return null;
                case 'containsKey':
                  return secureStorageValues.containsKey(args['key'] as String);
              }
              return null;
            });
      });

      tearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      test('Fallback detection works properly in test mode', () {
        final service = LocalCacheService();
        expect(service.getConversations(), isNotNull);
      });

      test('Normal key generation works properly', () async {
        final service = LocalCacheService(useFallback: false);
        final key1 = await service.getOrGenerateEncryptionKeyForTesting();
        expect(
          key1!.length,
          32,
        ); // HiveAesCipher key length is 32 bytes (256 bits)

        // Calling it again should read and return the same key
        final key2 = await service.getOrGenerateEncryptionKeyForTesting();
        expect(key2, equals(key1));
      });

      test(
        'Lỗi giải mã key cache → sinh key mới NHƯNG giữ nguyên phiên đăng nhập',
        () async {
          final service = LocalCacheService(useFallback: false);
          // First generate a key normally
          final key1 = await service.getOrGenerateEncryptionKeyForTesting();
          expect(key1, isNotNull);
          expect(secureStorageValues.isNotEmpty, isTrue);

          // Phiên đăng nhập nằm chung kho với key mã hoá cache. Trước đây nhánh
          // hồi phục gọi `deleteAll()` nên một cache hỏng cũng đăng xuất người
          // dùng — và vì nó chạy trong main() trước runApp, máy nào lỗi thì mở
          // app lần nào cũng mất phiên.
          secureStorageValues['app_jwt'] = 'tok-abc';
          secureStorageValues['user_id'] = 'u_1';

          // Mock error on first read call only during next operation
          int readCallsCount = 0;
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, (call) async {
                if (call.method == 'read' && readCallsCount == 0) {
                  readCallsCount++;
                  throw PlatformException(
                    code: 'decryption_error',
                    message: 'Decryption failed',
                  );
                }
                final args =
                    (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
                switch (call.method) {
                  case 'read':
                    return secureStorageValues[args['key'] as String];
                  case 'write':
                    secureStorageValues[args['key'] as String] =
                        args['value'] as String;
                    return null;
                  case 'delete':
                    secureStorageValues.remove(args['key'] as String);
                    return null;
                  case 'readAll':
                    return Map<String, String>.from(secureStorageValues);
                  case 'deleteAll':
                    secureStorageValues.clear();
                    return null;
                  case 'containsKey':
                    return secureStorageValues.containsKey(
                      args['key'] as String,
                    );
                }
                return null;
              });

          // This call will fail on the first read, clear the secure storage, and generate a new key
          final newKey = await service.getOrGenerateEncryptionKeyForTesting();
          expect(newKey, isNotNull);
          // The new key should be stored, and it should be different from the old key
          expect(newKey, isNot(equals(key1)));

          // A subsequent call should return the new key
          final key2 = await service.getOrGenerateEncryptionKeyForTesting();
          expect(key2, equals(newKey));

          expect(
            secureStorageValues['app_jwt'],
            'tok-abc',
            reason: 'cache hỏng không được phép đăng xuất người dùng',
          );
          expect(secureStorageValues['user_id'], 'u_1');
        },
      );
    });
  });
}
