import 'package:chat_frontend/data/models/contact_ref.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ContactRef.fromJson', () {
    test('Parse đầy đủ field (có avatarUrl)', () {
      final c = ContactRef.fromJson({
        'userId': 'u_charlie',
        'username': 'charlie',
        'displayName': 'Charlie',
        'avatarUrl': 'http://cdn/avatar.png',
      });
      expect(c.userId, 'u_charlie');
      expect(c.username, 'charlie');
      expect(c.displayName, 'Charlie');
      expect(c.avatarUrl, 'http://cdn/avatar.png');
    });

    test('Thiếu avatarUrl → null', () {
      final c = ContactRef.fromJson({
        'userId': 'u_x',
        'username': 'x',
        'displayName': 'X',
      });
      expect(c.avatarUrl, isNull);
    });
  });

  group('ContactRef.toJson', () {
    test('Skip avatarUrl khi null', () {
      const c = ContactRef(userId: 'u_x', username: 'x', displayName: 'X');
      final j = c.toJson();
      expect(j.containsKey('avatarUrl'), false);
      expect(j, {'userId': 'u_x', 'username': 'x', 'displayName': 'X'});
    });

    test('Include avatarUrl khi có', () {
      const c = ContactRef(
        userId: 'u_x',
        username: 'x',
        displayName: 'X',
        avatarUrl: 'http://cdn/x.png',
      );
      expect(c.toJson()['avatarUrl'], 'http://cdn/x.png');
    });
  });
}
