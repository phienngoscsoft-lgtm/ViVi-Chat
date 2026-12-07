// Sự kiện báo một tài khoản vừa bị khoá / mở khoá, đẩy qua kênh `system:<myId>`.
//
// Điều đáng khoá lại: payload thiếu userId thì bỏ qua (làm mới nhầm người còn
// tệ hơn chậm cập nhật), và thiếu `active` thì coi như còn hoạt động.
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AccountStatusChangedEvent.fromJson', () {
    test('Payload đầy đủ báo khoá → đọc đúng userId và active=false', () {
      final event = AccountStatusChangedEvent.fromJson({
        'type': 'user.account_status',
        'userId': 'u_alice',
        'active': false,
        'at': 1758000000000,
      });

      expect(event, isNotNull);
      expect(event!.userId, 'u_alice');
      expect(event.active, isFalse);
      expect(event.at, 1758000000000);
    });

    test('Payload báo mở khoá → active=true', () {
      final event = AccountStatusChangedEvent.fromJson({
        'userId': 'u_alice',
        'active': true,
        'at': 1758000000000,
      });

      expect(event!.active, isTrue);
    });

    test('Thiếu userId → null, không làm mới nhầm dữ liệu của người khác', () {
      expect(AccountStatusChangedEvent.fromJson({'active': false}), isNull);
      expect(
        AccountStatusChangedEvent.fromJson({'userId': '', 'active': false}),
        isNull,
      );
    });

    test('Thiếu active → mặc định còn hoạt động', () {
      expect(
        AccountStatusChangedEvent.fromJson({'userId': 'u_alice'})!.active,
        isTrue,
      );
    });

    test('Thiếu at → lấy thời điểm hiện tại thay vì 0', () {
      final before = DateTime.now().millisecondsSinceEpoch;

      final event = AccountStatusChangedEvent.fromJson({'userId': 'u_alice'})!;

      expect(event.at, greaterThanOrEqualTo(before));
    });
  });
}
