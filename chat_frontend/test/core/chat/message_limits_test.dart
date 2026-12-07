import 'package:chat_frontend/core/chat/message_limits.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('truncateMessageText', () {
    test('Text ngắn hơn giới hạn → giữ nguyên', () {
      const text = 'xin chào';
      expect(truncateMessageText(text), text);
    });

    test('Text đúng 4000 ký tự → giữ nguyên (biên không bị cắt)', () {
      final atLimit = 'a' * kMessageTextMaxLength;
      expect(truncateMessageText(atLimit).length, kMessageTextMaxLength);
    });

    test('Text dài hơn giới hạn → cắt còn đúng 4000 ký tự', () {
      final tooLong = 'a' * (kMessageTextMaxLength + 500);
      expect(truncateMessageText(tooLong).length, kMessageTextMaxLength);
    });

    test('Điểm cắt rơi giữa emoji → lùi 1 để không xẻ đôi cặp surrogate', () {
      // 3999 ký tự 'a' + emoji 2 code unit ⇒ điểm cắt 4000 rơi vào giữa emoji.
      final text = 'a' * (kMessageTextMaxLength - 1) + '😀😀';

      final result = truncateMessageText(text);

      expect(result.length, kMessageTextMaxLength - 1);
      expect(
        result.endsWith('a'),
        isTrue,
        reason: 'emoji bị cắt đôi phải bị bỏ hẳn',
      );
      expect(result.runes.every((r) => r < 0xD800 || r > 0xDFFF), isTrue);
    });
  });

  group('MessageLengthLimitingFormatter', () {
    const formatter = MessageLengthLimitingFormatter();

    TextEditingValue format(String text) => formatter.formatEditUpdate(
      TextEditingValue.empty,
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
    );

    test('Nhập trong giới hạn → giữ nguyên giá trị', () {
      final value = format('xin chào');
      expect(value.text, 'xin chào');
    });

    test('Dán vượt giới hạn → cắt về 4000 và đặt con trỏ cuối text', () {
      final value = format('a' * (kMessageTextMaxLength + 1000));

      expect(value.text.length, kMessageTextMaxLength);
      expect(value.selection.baseOffset, kMessageTextMaxLength);
    });
  });
}
