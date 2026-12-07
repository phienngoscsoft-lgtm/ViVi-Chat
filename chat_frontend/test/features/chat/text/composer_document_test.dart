import 'package:chat_frontend/data/models/message_text_format.dart';
import 'package:chat_frontend/features/chat/text/rich_composer/composer_document.dart';
import 'package:chat_frontend/features/chat/text/rich_composer/composer_format_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _bold = InlineStyle(bold: true);

ComposerDocument doc(
  String text, {
  List<TextSpanFormat> spans = const [],
  Map<int, ListLineFormat> lists = const {},
  int? cursor,
  TextSelection? selection,
}) => ComposerDocument(
  text,
  ComposerFormatState(spans: spans, lists: lists),
  selection ?? TextSelection.collapsed(offset: cursor ?? text.length),
);

void main() {
  group('ComposerFormatState', () {
    test('restyle tách đoạn cũ và gộp đoạn cùng kiểu liền kề', () {
      const state = ComposerFormatState(spans: [TextSpanFormat(0, 4, _bold)]);

      final italicMiddle = state.restyle(
        1,
        3,
        (style) => style.copyWith(italic: true),
      );

      expect(italicMiddle.spans, const [
        TextSpanFormat(0, 1, _bold),
        TextSpanFormat(1, 3, InlineStyle(bold: true, italic: true)),
        TextSpanFormat(3, 4, _bold),
      ]);
      expect(
        italicMiddle.restyle(1, 3, (style) => style.copyWith(italic: false)),
        state,
        reason: 'bỏ nghiêng thì ba đoạn đậm gộp lại như cũ',
      );
    });

    test('everyCharMatches xét cả khoảng không kiểu', () {
      const state = ComposerFormatState(spans: [TextSpanFormat(0, 2, _bold)]);

      expect(state.everyCharMatches(0, 2, (s) => s.bold), isTrue);
      expect(state.everyCharMatches(0, 3, (s) => s.bold), isFalse);
    });
  });

  group('ComposerDocument.replace — đoạn kiểu dời theo chữ', () {
    test('chèn trước đoạn → đoạn dời; chèn ngay sau đoạn → không kéo dài', () {
      final document = doc('xabc', spans: [const TextSpanFormat(1, 4, _bold)]);

      document.replace(0, 0, 'YY');
      expect(document.format.spans, const [TextSpanFormat(3, 6, _bold)]);

      document.replace(6, 6, 'z');
      expect(document.format.spans, const [TextSpanFormat(3, 6, _bold)]);
    });

    test('chèn giữa đoạn kèm kiểu khác → đoạn bị tách', () {
      final document = doc('abcd', spans: [const TextSpanFormat(0, 4, _bold)]);

      document.replace(2, 2, 'X');

      expect(document.format.spans, const [
        TextSpanFormat(0, 2, _bold),
        TextSpanFormat(3, 5, _bold),
      ]);
    });

    test('xoá chồng lên đoạn → đoạn bị cắt ngắn', () {
      final document = doc(
        'abcdef',
        spans: [const TextSpanFormat(2, 5, _bold)],
      );

      document.replace(1, 4, '');

      expect(document.text, 'aef');
      expect(document.format.spans, const [TextSpanFormat(1, 2, _bold)]);
    });

    test('vùng chọn dời theo chữ chèn trước nó', () {
      final document = doc('abc', cursor: 2);

      document.replace(0, 0, '12');

      expect(document.selection.baseOffset, 4);
    });
  });

  group('Danh sách', () {
    test('bật danh sách gạch đầu dòng cho 2 dòng đang chọn', () {
      // FR-002, US3 #1
      final document = doc(
        'Một\nHai',
        selection: const TextSelection(baseOffset: 0, extentOffset: 6),
      );

      document.toggleList(ListType.bullet);

      expect(document.text, '• Một\n• Hai');
      expect(document.format.lists.keys, [0, 1]);
    });

    test('bấm lại cùng loại → bỏ danh sách', () {
      final document = doc(
        '• Một',
        lists: {0: const ListLineFormat(0, ListType.bullet, 1)},
        cursor: 4,
      );

      document.toggleList(ListType.bullet);

      expect(document.text, 'Một');
      expect(document.format.lists, isEmpty);
    });

    test('đổi gạch đầu dòng sang đánh số thì viết lại tiền tố', () {
      final document = doc(
        '• Một\n• Hai',
        lists: {
          0: const ListLineFormat(0, ListType.bullet, 1),
          1: const ListLineFormat(1, ListType.bullet, 1),
        },
        selection: const TextSelection(baseOffset: 0, extentOffset: 9),
      );

      document.toggleList(ListType.ordered);

      expect(document.text, '1. Một\n2. Hai');
    });

    test('tăng cấp → lùi 4 dấu cách và đánh số lại cấp con từ 1', () {
      // FR-010, US3 #4
      final document = doc(
        '1. A\n2. B\n3. C',
        lists: {
          for (var line = 0; line < 3; line++)
            line: ListLineFormat(line, ListType.ordered, 1),
        },
        cursor: 8,
      );

      document.shiftListLevel(1);

      expect(document.text, '1. A\n    1. B\n2. C');
    });

    test('không tăng quá cấp 3, không giảm dưới cấp 1', () {
      final document = doc(
        '        – A',
        lists: {0: const ListLineFormat(0, ListType.bullet, 3)},
        cursor: 11,
      );

      document.shiftListLevel(1);
      expect(document.format.listAt(0)!.level, 3);

      document
        ..shiftListLevel(-1)
        ..shiftListLevel(-1)
        ..shiftListLevel(-1);
      expect(document.format.listAt(0)!.level, 1);
      expect(document.text, '• A');
    });

    test('xuống dòng ở mục có chữ → mục mới cùng cấp, số tự tăng', () {
      // FR-011, US3 #2
      final document = doc(
        '1. A\n',
        lists: {0: const ListLineFormat(0, ListType.ordered, 1)},
      );

      document.continueListAfterNewline(4);

      expect(document.text, '1. A\n2. ');
      expect(document.format.listAt(1)!.type, ListType.ordered);
      expect(document.selection.baseOffset, document.text.length);
    });

    test('xuống dòng ở mục trống → thoát danh sách, bỏ dấu xuống dòng', () {
      // US3 #3
      final document = doc(
        '• A\n• \n',
        lists: {
          0: const ListLineFormat(0, ListType.bullet, 1),
          1: const ListLineFormat(1, ListType.bullet, 1),
        },
      );

      document.continueListAfterNewline(6);

      expect(document.text, '• A\n');
      expect(document.format.listAt(1), isNull);
    });

    test('xuống dòng ở mục trống cấp 2 → lùi ra cấp 1', () {
      final document = doc(
        '• A\n    ◦ \n',
        lists: {
          0: const ListLineFormat(0, ListType.bullet, 1),
          1: const ListLineFormat(1, ListType.bullet, 2),
        },
      );

      document.continueListAfterNewline(10);

      expect(document.text, '• A\n• ');
      expect(document.format.listAt(1)!.level, 1);
    });

    test('dán nhiều dòng vào mục danh sách → mỗi dòng thành một mục', () {
      // FR-015
      final document = doc(
        '• x\ny\nz',
        lists: {0: const ListLineFormat(0, ListType.bullet, 1)},
      );

      document.extendListOverInsertedLines(2, 2);

      expect(document.text, '• x\n• y\n• z');
      expect(document.format.lists.length, 3);
    });

    test('sửa tay làm hỏng tiền tố → dòng bị bỏ khỏi danh sách', () {
      final document = doc(
        '•A',
        lists: {0: const ListLineFormat(0, ListType.bullet, 1)},
      );

      document.dropBrokenListLines();

      expect(document.format.lists, isEmpty);
    });
  });

  group('Tự đổi cặp dấu gõ tay (FR-007)', () {
    test('*xin chào* → đậm, bỏ hai dấu, con trỏ sau chữ', () {
      final document = doc('Gõ *xin chào*');

      expect(document.applyDelimiterAutoFormat(), isTrue);

      expect(document.text, 'Gõ xin chào');
      expect(document.format.spans, const [TextSpanFormat(3, 11, _bold)]);
      expect(document.selection.baseOffset, 11);
      expect(document.styleAfterAutoFormat, InlineStyle.none);
    });

    test('`code` → kiểu code', () {
      final document = doc('a `x`');

      document.applyDelimiterAutoFormat();

      expect(document.format.spans.single.style.code, isTrue);
    });

    test('tên biến NGO_VAN_PHIEN và phép tính 2*3* không bị đổi', () {
      expect(doc('NGO_VAN_').applyDelimiterAutoFormat(), isFalse);
      expect(doc('2*3*').applyDelimiterAutoFormat(), isFalse);
    });

    test('con trỏ đứng giữa từ (sau đó là chữ) → không đổi', () {
      final document = doc('*ab*c', cursor: 4);

      expect(document.applyDelimiterAutoFormat(), isFalse);
    });
  });

  test('toMessageFormat xuất danh sách theo thứ tự dòng', () {
    final document = doc(
      '• a\n• b',
      lists: {
        1: const ListLineFormat(1, ListType.bullet, 1),
        0: const ListLineFormat(0, ListType.bullet, 1),
      },
    );

    expect(document.toMessageFormat().lists.map((line) => line.line), [0, 1]);
  });
}
