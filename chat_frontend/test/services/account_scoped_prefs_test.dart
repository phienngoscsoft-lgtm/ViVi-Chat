// Ba dữ liệu cục bộ (hội thoại đã ẩn, mã PIN kho chat ẩn, tệp đã tải) từng lưu
// dưới khoá không mang id người dùng, nên máy dùng chung thì người đăng nhập sau
// thừa hưởng trạng thái của người trước — với mã PIN thì đó là lỗ hổng thật.
//
// Việc gắn id vào khoá phải làm mà KHÔNG được thổi bay dữ liệu của chính người
// đang dùng máy, nên có bước di trú một lần. Hai mặt đó được khoá lại ở đây.

import 'package:chat_frontend/features/chat/state/hidden_chat_pin_service.dart';
import 'package:chat_frontend/services/account_scoped_prefs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AccountScopedPrefs.resolveKey', () {
    test(
      'Khoá dùng chung của bản cũ → dời sang khoá có id rồi xoá khoá cũ',
      () async {
        // given — máy đã cài đặt từ bản trước, dữ liệu nằm ở khoá không có id
        SharedPreferences.setMockInitialValues({
          'hidden_conversations': ['c_1', 'c_2'],
        });
        final prefs = await SharedPreferences.getInstance();

        // when
        final key = await AccountScopedPrefs.resolveKey(
          prefs,
          'hidden_conversations',
          'u_a',
        );

        // then — người đang dùng máy giữ nguyên dữ liệu của mình
        expect(key, 'hidden_conversations_u_a');
        expect(prefs.getStringList(key), ['c_1', 'c_2']);
        expect(
          prefs.containsKey('hidden_conversations'),
          isFalse,
          reason: 'Xoá khoá cũ để tài khoản thứ hai không nhặt lại được',
        );
      },
    );

    test(
      'Tài khoản thứ hai trên cùng máy → không thấy dữ liệu đã di trú',
      () async {
        SharedPreferences.setMockInitialValues({
          'hidden_conversations': ['c_cua_a'],
        });
        final prefs = await SharedPreferences.getInstance();
        await AccountScopedPrefs.resolveKey(
          prefs,
          'hidden_conversations',
          'u_a',
        );

        final keyOfB = await AccountScopedPrefs.resolveKey(
          prefs,
          'hidden_conversations',
          'u_b',
        );

        expect(prefs.getStringList(keyOfB), isNull);
      },
    );

    test(
      'Đã có khoá theo tài khoản → không đụng vào, kể cả khi khoá cũ còn',
      () async {
        SharedPreferences.setMockInitialValues({
          'hidden_conversations': ['c_cu'],
          'hidden_conversations_u_a': ['c_moi'],
        });
        final prefs = await SharedPreferences.getInstance();

        final key = await AccountScopedPrefs.resolveKey(
          prefs,
          'hidden_conversations',
          'u_a',
        );

        expect(prefs.getStringList(key), ['c_moi']);
      },
    );
  });

  group(
    'HiddenChatPinService — PIN thuộc về tài khoản, không thuộc về máy',
    () {
      test('PIN của A không mở được kho chat ẩn của B', () async {
        // given — A đặt PIN 1234
        SharedPreferences.setMockInitialValues({});
        await HiddenChatPinService.savePin('u_a', '1234');

        // when / then — B đăng nhập trên cùng máy
        expect(await HiddenChatPinService.hasPin('u_b'), isFalse);
        expect(await HiddenChatPinService.verifyPin('u_b', '1234'), isFalse);
        expect(
          await HiddenChatPinService.verifyPin('u_a', '1234'),
          isTrue,
          reason: 'PIN của chính A thì vẫn phải dùng được',
        );
      });

      test('PIN đặt từ bản cũ → thuộc về tài khoản hỏi tới đầu tiên', () async {
        SharedPreferences.setMockInitialValues({
          'hidden_chat_pin_hash': HiddenChatPinService.hashPin('1234'),
        });

        expect(await HiddenChatPinService.verifyPin('u_a', '1234'), isTrue);
        expect(
          await HiddenChatPinService.verifyPin('u_b', '1234'),
          isFalse,
          reason: 'Di trú xong thì tài khoản khác không thừa hưởng nữa',
        );
      });

      test('Chưa đăng nhập → coi như chưa có PIN và không ghi gì', () async {
        SharedPreferences.setMockInitialValues({});

        expect(await HiddenChatPinService.savePin(null, '1234'), isFalse);
        expect(await HiddenChatPinService.hasPin(null), isFalse);
        expect(await HiddenChatPinService.verifyPin(null, '1234'), isFalse);
      });
    },
  );
}
