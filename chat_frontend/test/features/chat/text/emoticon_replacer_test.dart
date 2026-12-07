import 'package:chat_frontend/features/chat/emoji/chomp_emoticon.dart';
import 'package:chat_frontend/features/chat/text/emoticon_replacer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Dựng giá trị ô soạn với con trỏ ở cuối — đúng trạng thái sau khi gõ.
  TextEditingValue typed(String text) => TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );

  group('convertEmoticonBeforeCaret — đổi ngay khi gõ xong', () {
    test('`:)` → 🙂 ngay, không phải đợi dấu cách', () {
      final result = convertEmoticonBeforeCaret(typed(':)'));
      expect(result!.value.text, '🙂');
      expect(result.value.selection.baseOffset, '🙂'.length);
    });

    test('`:D` → 😄, con trỏ giữ ở cuối', () {
      final result = convertEmoticonBeforeCaret(typed(':D'));
      expect(result!.value.text, '😄');
      expect(result.value.selection.baseOffset, '😄'.length);
    });

    test('Không phân biệt hoa/thường (`:d` = `:D`)', () {
      expect(convertEmoticonBeforeCaret(typed(':d'))!.value.text, '😄');
    });

    test('Emoticon nằm cuối câu, đứng sau khoảng trắng → đổi', () {
      expect(
        convertEmoticonBeforeCaret(typed('chào bạn :D'))!.value.text,
        'chào bạn 😄',
      );
    });

    test('Giữ nguyên phần văn bản sau con trỏ', () {
      final result = convertEmoticonBeforeCaret(
        const TextEditingValue(
          text: ':D nhé',
          selection: TextSelection.collapsed(offset: 2),
        ),
      );
      expect(result!.value.text, '😄 nhé');
      expect(result.value.selection.baseOffset, '😄'.length);
    });

    test('Khớp emoticon dài nhất (`>:(` chứ không phải `:(`)', () {
      expect(convertEmoticonBeforeCaret(typed('>:('))!.value.text, '😠');
    });

    test('`<3` → ❤️', () {
      expect(convertEmoticonBeforeCaret(typed('yêu <3'))!.value.text, 'yêu ❤️');
    });
  });

  group('convertEmoticonBeforeCaret — chốt khi con trỏ qua ranh giới', () {
    test('`:)` + dấu cách → 🙂 và giữ dấu cách', () {
      final result = convertEmoticonBeforeCaret(typed(':) '));
      expect(result!.value.text, '🙂 ');
      expect(result.value.selection.baseOffset, '🙂 '.length);
    });

    test('`:(` + xuống dòng → 🙁', () {
      expect(
        convertEmoticonBeforeCaret(typed('buồn :(\n'))!.value.text,
        'buồn 🙁\n',
      );
    });

    test('Dấu cách thứ hai không chốt lại gì nữa', () {
      expect(convertEmoticonBeforeCaret(typed('🙂  ')), isNull);
    });
  });

  group('convertEmoticonBeforeCaret — không đụng vào văn bản thường', () {
    test(
      '`http://` không thành `http😕` (`:` không đứng sau khoảng trắng)',
      () {
        expect(convertEmoticonBeforeCaret(typed('http:/')), isNull);
        expect(convertEmoticonBeforeCaret(typed('http://')), isNull);
      },
    );

    test('Emoticon dính liền chữ (`a:D`) → không đổi', () {
      expect(convertEmoticonBeforeCaret(typed('a:D')), isNull);
    });

    test('Chuỗi không có trong bảng → không đổi', () {
      expect(convertEmoticonBeforeCaret(typed('chào bạn')), isNull);
    });

    test('Đang bôi đen (selection không collapsed) → không đổi', () {
      expect(
        convertEmoticonBeforeCaret(
          const TextEditingValue(
            text: ':D',
            selection: TextSelection(baseOffset: 0, extentOffset: 2),
          ),
        ),
        isNull,
      );
    });

    test('Ô rỗng / chưa có con trỏ → không đổi', () {
      expect(convertEmoticonBeforeCaret(const TextEditingValue()), isNull);
    });
  });

  group('replaceStandaloneEmoticons — chốt lúc gửi', () {
    test('Emoticon cuối câu chưa có dấu cách phía sau → đổi', () {
      expect(replaceStandaloneEmoticons('hí hí :)'), 'hí hí 🙂');
    });

    test('Nhiều emoticon trong một tin', () {
      expect(replaceStandaloneEmoticons(':) rồi :('), '🙂 rồi 🙁');
    });

    test('Ưu tiên emoticon dài (`:))` không bị cắt thành `:)`)', () {
      expect(replaceStandaloneEmoticons('vui :))'), 'vui 😆');
    });

    test('Emoticon dính vào từ khác → giữ nguyên', () {
      expect(
        replaceStandaloneEmoticons('xem http://a.com/x :| nhé'),
        'xem http://a.com/x 😐 nhé',
      );
    });

    test('Text không chứa emoticon → trả nguyên văn', () {
      expect(replaceStandaloneEmoticons('chào bạn'), 'chào bạn');
    });

    test('Text rỗng → trả rỗng', () {
      expect(replaceStandaloneEmoticons(''), '');
    });
  });

  group('EmoticonInputFormatter — chỉ đổi khi đang gõ thêm', () {
    test('Gõ thêm ký tự hoàn tất emoticon → đổi', () {
      final result = EmoticonInputFormatter().formatEditUpdate(
        typed(':'),
        typed(':D'),
      );
      expect(result.text, '😄');
    });

    test('Xoá lùi (text ngắn đi) → giữ nguyên, không đổi', () {
      final result = EmoticonInputFormatter().formatEditUpdate(
        typed(':D x'),
        typed(':D'),
      );
      expect(result.text, ':D');
    });
  });

  group('EmoticonInputFormatter — bàn phím đang gõ dở (composing)', () {
    /// Giá trị ô soạn khi bàn phím còn giữ [composing] ở trạng thái gõ dở
    /// (gạch chân), con trỏ ở cuối.
    TextEditingValue composingValue(String text, TextRange composing) =>
        TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
          composing: composing,
        );

    test(
      'VBoard/Gboard gõ `:v` (chữ `v` còn gõ dở) → đổi ngay, bỏ vùng gõ dở',
      () {
        final result = EmoticonInputFormatter().formatEditUpdate(
          typed(':'),
          composingValue(':v', const TextRange(start: 1, end: 2)),
        );
        expect(result.text, chompEmoticonPlaceholder);
        expect(result.composing, TextRange.empty);
        expect(result.selection.baseOffset, chompEmoticonPlaceholder.length);
      },
    );

    test('Cả emoticon `:D` đang gõ dở → đổi ngay', () {
      final result = EmoticonInputFormatter().formatEditUpdate(
        typed(':'),
        composingValue(':D', const TextRange(start: 0, end: 2)),
      );
      expect(result.text, '😄');
    });

    test('Emoticon cuối câu đang gõ dở → chỉ đổi emoticon, giữ chữ trước', () {
      final result = EmoticonInputFormatter().formatEditUpdate(
        typed('vui quá :'),
        composingValue('vui quá :v', const TextRange(start: 9, end: 10)),
      );
      expect(result.text, 'vui quá $chompEmoticonPlaceholder');
    });

    test('Vùng gõ dở trùm ra ngoài emoticon (IME ghép cả cụm) → đợi chốt', () {
      final result = EmoticonInputFormatter().formatEditUpdate(
        typed('ok :'),
        composingValue('ok :D', const TextRange(start: 0, end: 5)),
      );
      expect(result.text, 'ok :D');
    });

    test('Emoticon còn dài thêm được (`:)` → `:))`) → đợi chốt', () {
      final result = EmoticonInputFormatter().formatEditUpdate(
        typed(':'),
        composingValue(':)', const TextRange(start: 0, end: 2)),
      );
      expect(result.text, ':)');
    });

    test('Chữ thường đang gõ dở (không phải emoticon) → giữ nguyên', () {
      final result = EmoticonInputFormatter().formatEditUpdate(
        typed('vu'),
        composingValue('vui', const TextRange(start: 0, end: 3)),
      );
      expect(result.text, 'vui');
      expect(result.composing, const TextRange(start: 0, end: 3));
    });
  });

  group('EmoticonInputFormatter — gõ tiếp làm emoticon dài ra', () {
    /// Gõ [text] từng ký tự một qua formatter, trả text cuối cùng trong ô soạn.
    String typeCharByChar(String text) {
      final formatter = EmoticonInputFormatter();
      var value = const TextEditingValue();
      for (final char in text.split('')) {
        final next = typed('${value.text}$char');
        value = formatter.formatEditUpdate(value, next);
      }
      return value.text;
    }

    test('`:)` → 🙂 ngay khi gõ xong', () {
      expect(typeCharByChar(':)'), '🙂');
    });

    test('Gõ thêm `)` → hoàn nguyên 🙂 rồi nâng thành 😆 (`:))`)', () {
      expect(typeCharByChar(':))'), '😆');
    });

    test('`=))` cũng nâng được từ `=)`', () {
      expect(typeCharByChar('=))'), '🤣');
    });

    test('`:((` nâng được từ `:(`', () {
      expect(typeCharByChar(':(('), '😭');
    });

    test('Gõ `)` thứ ba → không nâng nữa, `)` đứng sau emoji', () {
      expect(typeCharByChar(':)))'), '😆)');
    });

    test(
      'Ký tự tiếp theo không kéo dài được → giữ emoji, gõ tiếp bình thường',
      () {
        expect(typeCharByChar(':D ok'), '😄 ok');
      },
    );

    test('Emoticon giữa câu vẫn đổi và nâng đúng', () {
      expect(typeCharByChar('vui :)) nhé'), 'vui 😆 nhé');
    });
  });

  group('`:v` — biểu tượng tự vẽ kiểu Zalo, gửi đi vẫn là chữ `:v`', () {
    test('Gõ `:v` → ô soạn giữ ký tự giữ chỗ (1 ký tự) để vẽ biểu tượng', () {
      final result = convertEmoticonBeforeCaret(typed('haha :v'));
      expect(result!.value.text, 'haha $chompEmoticonPlaceholder');
      expect(
        result.value.selection.baseOffset,
        'haha $chompEmoticonPlaceholder'.length,
      );
    });

    test('`:V` viết hoa cũng thành biểu tượng', () {
      expect(
        convertEmoticonBeforeCaret(typed(':V'))!.value.text,
        chompEmoticonPlaceholder,
      );
    });

    test('`abc:v` dính liền chữ → giữ nguyên chữ', () {
      expect(convertEmoticonBeforeCaret(typed('abc:v')), isNull);
    });

    test('Gửi đi: ký tự giữ chỗ trả về chữ `:v`', () {
      expect(
        messageTextFromComposer('haha $chompEmoticonPlaceholder nhé'),
        'haha :v nhé',
      );
    });

    test('Gửi đi: `:v` cuối câu chưa kịp đổi vẫn là chữ `:v`', () {
      expect(messageTextFromComposer('haha :v'), 'haha :v');
    });

    test('Gửi đi: emoticon thường vẫn thành emoji như cũ', () {
      expect(messageTextFromComposer('chào :) :v'), 'chào 🙂 :v');
    });
  });
}
