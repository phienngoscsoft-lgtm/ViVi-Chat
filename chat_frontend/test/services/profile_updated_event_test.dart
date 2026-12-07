// Đồng bộ tên hiển thị — sự kiện `profile.updated` đến trên kênh
// `system:<myId>`. Tên trong payload đã được server áp biệt danh của CHÍNH
// người nhận, nên client ghi đè thẳng không cần kiểm tra gì thêm.

import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ProfileUpdatedEvent.fromJson', () {
    test('parse đầy đủ payload profile.updated', () {
      final event = ProfileUpdatedEvent.fromJson({
        'type': 'profile.updated',
        'id': 'u_alice',
        'displayName': 'Alice Nguyễn',
        'at': 1700000000000,
      });

      expect(event, isNotNull);
      expect(event!.id, 'u_alice');
      expect(event.displayName, 'Alice Nguyễn');
      expect(event.ts, 1700000000000);
    });

    test('thiếu mốc thời gian → tự lấy thời điểm nhận, không ném', () {
      final event = ProfileUpdatedEvent.fromJson({
        'type': 'profile.updated',
        'id': 'u_alice',
        'displayName': 'Alice',
      });

      expect(event, isNotNull);
      expect(event!.ts, isPositive);
    });

    test('tên rỗng → null, tránh xoá trắng tên đang hiển thị', () {
      expect(
        ProfileUpdatedEvent.fromJson({
          'type': 'profile.updated',
          'id': 'u_alice',
          'displayName': '',
        }),
        isNull,
      );
    });

    test('thiếu id → null', () {
      expect(
        ProfileUpdatedEvent.fromJson({
          'type': 'profile.updated',
          'displayName': 'Alice',
        }),
        isNull,
      );
    });
  });
}
