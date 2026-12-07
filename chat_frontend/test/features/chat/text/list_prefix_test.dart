import 'package:chat_frontend/core/text/text_format_tokens.dart';
import 'package:chat_frontend/features/chat/text/list_prefix.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('listPrefixFor', () {
    test('gạch đầu dòng 3 cấp: •, ◦, – với 4 dấu cách mỗi cấp', () {
      expect(listPrefixFor(ListType.bullet, 1), '• ');
      expect(listPrefixFor(ListType.bullet, 2), '    ◦ ');
      expect(listPrefixFor(ListType.bullet, 3), '        – ');
    });

    test('đánh số mang số thứ tự', () {
      expect(listPrefixFor(ListType.ordered, 1, number: 12), '12. ');
      expect(listPrefixFor(ListType.ordered, 2, number: 3), '    3. ');
    });
  });

  group('parseListPrefix', () {
    test('đọc được cấp, ký hiệu và độ dài tiền tố', () {
      final parsed = parseListPrefix('    2. Kế hoạch')!;

      expect(parsed.level, 2);
      expect(parsed.marker, '2.');
      expect(parsed.length, 7);
    });

    test('dòng không có tiền tố hợp lệ → null', () {
      expect(parseListPrefix('Kế hoạch'), isNull);
      expect(parseListPrefix('•Kế hoạch'), isNull, reason: 'thiếu dấu cách');
      expect(parseListPrefix('  • lệch thụt lề'), isNull);
    });
  });

  group('orderedNumbersByLine', () {
    ({ListType type, int level})? entryOf(
      Map<int, ({ListType type, int level})> entries,
      int line,
    ) => entries[line];

    test('đánh số liên tục, cấp con đếm lại sau mỗi mục cấp cha', () {
      final entries = {
        0: (type: ListType.ordered, level: 1),
        1: (type: ListType.ordered, level: 2),
        2: (type: ListType.ordered, level: 2),
        3: (type: ListType.ordered, level: 1),
        4: (type: ListType.ordered, level: 2),
      };

      final numbers = orderedNumbersByLine(5, (line) => entryOf(entries, line));

      expect(numbers, {0: 1, 1: 1, 2: 2, 3: 2, 4: 1});
    });

    test('dòng thường làm đứt dãy số', () {
      final entries = {
        0: (type: ListType.ordered, level: 1),
        2: (type: ListType.ordered, level: 1),
      };

      expect(orderedNumbersByLine(3, (line) => entryOf(entries, line)), {
        0: 1,
        2: 1,
      });
    });
  });
}
