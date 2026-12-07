import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';

void main() {
  group('SystemMessageNotifyEvent.fromJson', () {
    test('parse đầy đủ payload DM message.notify', () {
      final event = SystemMessageNotifyEvent.fromJson({
        'type': 'message.notify',
        'conversationId': 'c_123',
        'isRoom': false,
        'from': 'u_alice',
        'senderName': 'Alice',
        'messageId': 'm_1',
        'contentType': 'text',
        'text': 'Xin chào',
        'at': 1700000000000,
      });

      expect(event.conversationId, 'c_123');
      expect(event.isRoom, false);
      expect(event.from, 'u_alice');
      expect(event.senderName, 'Alice');
      expect(event.messageId, 'm_1');
      expect(event.contentType, 'text');
      expect(event.text, 'Xin chào');
      expect(event.attachmentName, isNull);
      expect(event.at, 1700000000000);
    });

    test('tin file có attachmentName → parse tên file', () {
      final event = SystemMessageNotifyEvent.fromJson({
        'type': 'message.notify',
        'conversationId': 'c_123',
        'isRoom': false,
        'from': 'u_alice',
        'senderName': 'Alice',
        'messageId': 'm_2',
        'contentType': 'file',
        'text': '',
        'attachmentName': 'a.pdf',
        'at': 1700000000000,
      });

      expect(event.contentType, 'file');
      expect(event.attachmentName, 'a.pdf');
    });

    test('attachmentName rỗng → null (coi như không có tên)', () {
      final event = SystemMessageNotifyEvent.fromJson({
        'type': 'message.notify',
        'contentType': 'file',
        'attachmentName': '',
      });

      expect(event.attachmentName, isNull);
    });

    test('parse payload nhóm với isRoom=true', () {
      final event = SystemMessageNotifyEvent.fromJson({
        'type': 'message.notify',
        'conversationId': 'c_room',
        'isRoom': true,
        'from': 'u_bob',
        'senderName': 'Bob',
        'messageId': 'm_9',
        'contentType': 'image',
        'text': '',
        'at': 1700000000001,
      });

      expect(event.isRoom, true);
      expect(event.conversationId, 'c_room');
      expect(event.contentType, 'image');
      expect(event.text, isEmpty);
    });

    test('field thiếu → dùng mặc định an toàn (không ném)', () {
      final event = SystemMessageNotifyEvent.fromJson({
        'type': 'message.notify',
      });

      expect(event.conversationId, isEmpty);
      expect(event.isRoom, false);
      expect(event.from, isEmpty);
      expect(event.senderName, isEmpty);
      expect(event.messageId, isEmpty);
      expect(event.contentType, 'text');
      expect(event.text, isEmpty);
      expect(event.at, isPositive);
    });
  });
}
