import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/services/callkit_call_id.dart';

/// iOS: CallKit chỉ nhận UUID, còn id cuộc gọi là `call_<ULID>`.
void main() {
  // Cặp giá trị mẫu trong đặc tả ULID; backend kiểm cùng cặp này ở
  // CallKitUuidTest.java — hai bên lệch nhau là iPhone đổ chuông cho một cuộc
  // gọi mà app không nhận ra.
  const callId = 'call_01ARZ3NDEKTSV4RRFFQ69G5FAV';
  const uuid = '01563e3a-b5d3-d676-4c61-efb99302bd5b';

  group('callKitUuidForCallId — id cuộc gọi sang UUID của CallKit', () {
    test('call_<ULID> → UUID mang đúng 128 bit của ULID', () {
      expect(callKitUuidForCallId(callId), uuid);
    });

    test('ULID viết thường cho cùng một UUID', () {
      expect(callKitUuidForCallId('call_01arz3ndektsv4rrffq69g5fav'), uuid);
    });

    test('ULID nhỏ nhất và lớn nhất → UUID toàn 0 và toàn f', () {
      expect(
        callKitUuidForCallId('call_00000000000000000000000000'),
        '00000000-0000-0000-0000-000000000000',
      );
      expect(
        callKitUuidForCallId('call_7ZZZZZZZZZZZZZZZZZZZZZZZZZ'),
        'ffffffff-ffff-ffff-ffff-ffffffffffff',
      );
    });

    test('thiếu tiền tố call_ → null', () {
      expect(callKitUuidForCallId('01ARZ3NDEKTSV4RRFFQ69G5FAV'), isNull);
    });

    test('phần sau tiền tố không đủ 26 ký tự → null', () {
      expect(callKitUuidForCallId('call_1'), isNull);
    });

    test('ký tự ngoài bảng mã ULID (U) → null', () {
      expect(callKitUuidForCallId('call_01ARZ3NDEKTSV4RRFFQ69G5FAU'), isNull);
    });

    test('ULID vượt 128 bit (ký tự đầu lớn hơn 7) → null', () {
      expect(callKitUuidForCallId('call_80000000000000000000000000'), isNull);
    });
  });

  group('callIdForCallKitUuid — UUID của CallKit về id cuộc gọi', () {
    test('UUID → đúng call_<ULID> ban đầu', () {
      expect(callIdForCallKitUuid(uuid), callId);
    });

    test('iOS trả UUID chữ hoa → vẫn ra cùng id cuộc gọi', () {
      expect(callIdForCallKitUuid(uuid.toUpperCase()), callId);
    });

    test('đổi đi rồi đổi về giữ nguyên id với nhiều ULID khác nhau', () {
      const callIds = [
        'call_01KXQGRYN5YHY54KQBMPP7ZNFQ',
        'call_00000000000000000000000001',
        'call_7ZZZZZZZZZZZZZZZZZZZZZZZZZ',
      ];
      for (final id in callIds) {
        expect(callIdForCallKitUuid(callKitUuidForCallId(id)!), id);
      }
    });

    test('chuỗi không phải UUID → null', () {
      expect(callIdForCallKitUuid('call_1'), isNull);
      expect(
        callIdForCallKitUuid('zz563e3a-b5d3-d676-4c61-efb99302bd5b'),
        isNull,
      );
    });
  });
}
