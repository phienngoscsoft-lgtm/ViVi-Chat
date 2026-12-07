import 'package:chat_frontend/features/chat/emoji/emoji_only_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('isEmojiOnlyText', () {
    test('tin chỉ có emoji → true', () {
      for (final text in [
        '😀',
        '😀 😀',
        '👍🏽',
        '❤️',
        '👨‍👩‍👧',
        '🇻🇳',
        ' 🐢 ',
      ]) {
        expect(isEmojiOnlyText(text), isTrue, reason: 'tin "$text"');
      }
    });

    test('tin chỉ có dấu câu → false, không bị phóng to như emoji', () {
      for (final text in ['.', '. ,', '?', '!!!', '...', ':)', '-']) {
        expect(isEmojiOnlyText(text), isFalse, reason: 'tin "$text"');
      }
    });

    test('tin có chữ hoặc số kèm emoji → false', () {
      for (final text in ['ok 😀', '😀 nhé', '5 👍']) {
        expect(isEmojiOnlyText(text), isFalse, reason: 'tin "$text"');
      }
    });

    test('tin chỉ có `:v` (vẽ thành biểu tượng) → true, vẽ cỡ emoji', () {
      for (final text in [':v', ':V', ' :v ', ':v :v', '😀 :v']) {
        expect(isEmojiOnlyText(text), isTrue, reason: 'tin "$text"');
      }
    });

    test('`:v` kèm chữ hoặc dính liền chữ → false', () {
      for (final text in ['haha :v', ':v nhé', 'abc:v', ':vv']) {
        expect(isEmojiOnlyText(text), isFalse, reason: 'tin "$text"');
      }
    });

    test('tin rỗng hoặc toàn khoảng trắng → false', () {
      expect(isEmojiOnlyText(''), isFalse);
      expect(isEmojiOnlyText('   '), isFalse);
    });
  });
}
