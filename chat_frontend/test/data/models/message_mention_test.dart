import 'package:chat_frontend/data/models/message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> baseJson({
    List<String>? mentionedUserIds,
    bool? mentionsAll,
  }) => {
    'id': 'm_1',
    'from': 'u_alice',
    'to': 'c_room',
    'text': 'chào @Bob',
    'ts': 1720000000000,
    'mentionedUserIds': ?mentionedUserIds,
    'mentionsAll': ?mentionsAll,
  };

  group('ChatMessage @mention — fromJson', () {
    test('Có mentionedUserIds → parse thành danh sách userId', () {
      final msg = ChatMessage.fromJson(baseJson(mentionedUserIds: ['u_bob']));
      expect(msg.mentionedUserIds, ['u_bob']);
      expect(msg.mentionsAll, isFalse);
    });

    test('mentionsAll=true → parse đúng cờ', () {
      final msg = ChatMessage.fromJson(baseJson(mentionsAll: true));
      expect(msg.mentionsAll, isTrue);
    });

    test('Thiếu field mention → mặc định rỗng, false (không ném)', () {
      final msg = ChatMessage.fromJson(baseJson());
      expect(msg.mentionedUserIds, isEmpty);
      expect(msg.mentionsAll, isFalse);
    });
  });

  group('ChatMessage @mention — toJson', () {
    test('Bỏ qua field khi rỗng/false (payload gọn)', () {
      const msg = ChatMessage(id: 'm_1', from: 'a', to: 'b', text: 'x', ts: 1);
      final json = msg.toJson();
      expect(json.containsKey('mentionedUserIds'), isFalse);
      expect(json.containsKey('mentionsAll'), isFalse);
    });

    test('Roundtrip giữ nguyên mention', () {
      const msg = ChatMessage(
        id: 'm_1',
        from: 'a',
        to: 'b',
        text: 'x',
        ts: 1,
        mentionedUserIds: ['u_bob', 'u_carol'],
        mentionsAll: true,
      );
      final back = ChatMessage.fromJson(msg.toJson());
      expect(back.mentionedUserIds, ['u_bob', 'u_carol']);
      expect(back.mentionsAll, isTrue);
    });
  });
}
