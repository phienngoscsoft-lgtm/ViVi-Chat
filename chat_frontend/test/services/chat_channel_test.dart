import 'package:chat_frontend/services/chat_channel.dart';
import 'package:flutter_test/flutter_test.dart';

/// `chatIdFromChannel` là chỗ duy nhất suy khoá chat từ tên kênh Centrifugo.
/// Sai ở đây thì cache offline bị dọn nhầm hội thoại (hoặc không dọn gì).
void main() {
  group('chatIdFromChannel', () {
    const myId = 'u_alice';

    test('Kênh nhóm → id nhóm, không cần biết mình là ai', () {
      expect(chatIdFromChannel('chat:room:c_abc123', null), 'c_abc123');
      expect(chatIdFromChannel('chat:room:c_abc123', myId), 'c_abc123');
    });

    test('Kênh DM → id người đối diện, bất kể mình đứng trước hay sau', () {
      expect(chatIdFromChannel('chat:dm:u_alice_u_bob', myId), 'u_bob');
      expect(chatIdFromChannel('chat:dm:u_bob_u_alice', myId), 'u_bob');
    });

    test('Kênh DM nhưng thiếu myUserId → null (không đoán bừa)', () {
      expect(chatIdFromChannel('chat:dm:u_alice_u_bob', null), isNull);
      expect(chatIdFromChannel('chat:dm:u_alice_u_bob', ''), isNull);
    });

    test('Kênh DM của hai người khác → null', () {
      expect(chatIdFromChannel('chat:dm:u_bob_u_carol', myId), isNull);
    });

    test('Kênh không phải kênh chat → null', () {
      expect(chatIdFromChannel('system:u_alice', myId), isNull);
      expect(chatIdFromChannel('typing:room:c_abc', myId), isNull);
    });
  });

  group('roomIdFromChannel', () {
    test('Kênh nhóm → id hội thoại nhóm', () {
      expect(roomIdFromChannel('chat:room:c_abc123'), 'c_abc123');
    });

    test('Kênh DM hoặc kênh khác → null (không phải nhóm nào cả)', () {
      expect(roomIdFromChannel('chat:dm:u_alice_u_bob'), isNull);
      expect(roomIdFromChannel('system:u_alice'), isNull);
    });

    test('Kênh nhóm thiếu id → null thay vì chuỗi rỗng', () {
      expect(roomIdFromChannel('chat:room:'), isNull);
    });
  });
}
