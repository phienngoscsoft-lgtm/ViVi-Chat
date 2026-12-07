import 'package:chat_frontend/data/models/message.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature 032 — avatar người gửi đi kèm payload tin nhắn nhóm. Đây là nguồn
/// DUY NHẤT đủ tin cậy để vẽ avatar đúng người gửi lên thông báo hệ thống: lúc
/// thông báo nổi lên, app thường không mở nhóm đó nên không có sẵn danh sách
/// thành viên trong bộ nhớ.
void main() {
  Map<String, dynamic> roomMessageJson({Object? senderAvatar}) => {
    'id': 'm_1',
    'from': 'u_alice',
    'to': 'c_room',
    'text': 'chào cả nhà',
    'ts': 1720000000000,
    'senderName': 'Alice',
    'senderAvatar': ?senderAvatar,
  };

  const avatarJson = {
    'smallUrl': 'https://cdn.example.com/user/base/64.jpg',
    'mediumUrl': 'https://cdn.example.com/user/base/128.jpg',
    'largeUrl': 'https://cdn.example.com/user/base/256.jpg',
    'xlargeUrl': 'https://cdn.example.com/user/base/512.jpg',
  };

  group('ChatMessage.senderAvatar — fromJson', () {
    test('Server gửi senderAvatar → parse đủ 4 size', () {
      final msg = ChatMessage.fromJson(
        roomMessageJson(senderAvatar: avatarJson),
      );

      expect(msg.senderAvatar, isNotNull);
      expect(msg.senderAvatar!.smallUrl, avatarJson['smallUrl']);
      expect(msg.senderAvatar!.xlargeUrl, avatarJson['xlargeUrl']);
    });

    test('Thiếu senderAvatar (DM, người gửi chưa có ảnh, server cũ) → null, '
        'không ném', () {
      final msg = ChatMessage.fromJson(roomMessageJson());

      expect(msg.senderAvatar, isNull);
      expect(
        msg.senderName,
        'Alice',
        reason: 'các field khác vẫn parse bình thường',
      );
    });
  });

  group('ChatMessage.senderAvatar — giữ qua vòng đời tin nhắn', () {
    test('copyWith (recall, reaction, bookmark…) → giữ nguyên senderAvatar', () {
      // Thông báo có thể được dựng từ bản đã copyWith, nên field này không được
      // rơi mất giữa đường.
      final msg = ChatMessage.fromJson(
        roomMessageJson(senderAvatar: avatarJson),
      );

      final updated = msg.copyWith(isBookmarked: true);

      expect(updated.senderAvatar?.smallUrl, avatarJson['smallUrl']);
    });

    test(
      'toJson → round-trip lại ra đúng avatar (cache cục bộ không mất ảnh)',
      () {
        final original = ChatMessage.fromJson(
          roomMessageJson(senderAvatar: avatarJson),
        );

        final restored = ChatMessage.fromJson(original.toJson());

        expect(restored.senderAvatar?.mediumUrl, avatarJson['mediumUrl']);
      },
    );
  });
}
