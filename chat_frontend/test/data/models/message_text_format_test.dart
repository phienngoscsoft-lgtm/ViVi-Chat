import 'package:chat_frontend/data/models/message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MessageTextFormat — JSON', () {
    test('khứ hồi giữ nguyên đoạn kiểu và dòng danh sách', () {
      const format = MessageTextFormat(
        spans: [
          TextSpanFormat(
            0,
            7,
            InlineStyle(
              bold: true,
              size: TextSizeLevel.large,
              color: TextColorToken.red,
            ),
          ),
        ],
        lists: [ListLineFormat(1, ListType.bullet, 1)],
      );

      expect(MessageTextFormat.tryParse(format.toJson()), format);
    });

    test('cờ false và giá trị mặc định bị bỏ khỏi JSON cho gọn', () {
      const span = TextSpanFormat(0, 3, InlineStyle(italic: true));

      expect(span.toJson(), {'s': 0, 'e': 3, 'i': true});
      expect(const MessageTextFormat().toJson(), {'v': 1});
    });

    test('phần tử hỏng bị bỏ, không ném lỗi', () {
      final parsed = MessageTextFormat.tryParse({
        'v': 1,
        'spans': [
          {'s': 0},
          {'s': 0, 'e': 2, 'b': true, 'color': 'pink'},
        ],
        'lists': [
          {'line': 0, 'type': 'checkbox', 'level': 1},
          {'line': 1, 'type': 'ordered', 'level': 9},
          {'line': 2, 'type': 'ordered', 'level': 2},
        ],
      })!;

      expect(parsed.spans, [
        const TextSpanFormat(0, 2, InlineStyle(bold: true)),
      ]);
      expect(parsed.lists, [const ListLineFormat(2, ListType.ordered, 2)]);
    });

    test('không phải object hoặc thiếu v → null', () {
      expect(MessageTextFormat.tryParse(null), isNull);
      expect(MessageTextFormat.tryParse('x'), isNull);
      expect(MessageTextFormat.tryParse({'spans': []}), isNull);
    });

    test('phiên bản lạ → đọc được nhưng báo không hỗ trợ', () {
      final parsed = MessageTextFormat.tryParse({'v': 2})!;

      expect(parsed.isSupportedVersion, isFalse);
    });
  });

  group('MessageTextFormat.normalized', () {
    test('kẹp vị trí, bỏ đoạn rỗng/không kiểu, bỏ đoạn chồng', () {
      const format = MessageTextFormat(
        spans: [
          TextSpanFormat(4, 99, InlineStyle(bold: true)),
          TextSpanFormat(0, 3, InlineStyle(italic: true)),
          TextSpanFormat(2, 5, InlineStyle(underline: true)),
          TextSpanFormat(3, 3, InlineStyle(bold: true)),
          TextSpanFormat(3, 4, InlineStyle.none),
        ],
      );

      final normalized = format.normalized(textLength: 6, lineCount: 1);

      expect(normalized.spans, const [
        TextSpanFormat(0, 3, InlineStyle(italic: true)),
        TextSpanFormat(4, 6, InlineStyle(bold: true)),
      ]);
    });

    test('gộp hai đoạn liền kề cùng kiểu', () {
      const format = MessageTextFormat(
        spans: [
          TextSpanFormat(0, 2, InlineStyle(bold: true)),
          TextSpanFormat(2, 5, InlineStyle(bold: true)),
        ],
      );

      expect(format.normalized(textLength: 5, lineCount: 1).spans, const [
        TextSpanFormat(0, 5, InlineStyle(bold: true)),
      ]);
    });

    test('bỏ dòng danh sách ngoài số dòng và trùng dòng', () {
      const format = MessageTextFormat(
        lists: [
          ListLineFormat(3, ListType.bullet, 1),
          ListLineFormat(1, ListType.bullet, 1),
          ListLineFormat(1, ListType.ordered, 1),
        ],
      );

      expect(format.normalized(textLength: 5, lineCount: 2).lists, const [
        ListLineFormat(1, ListType.bullet, 1),
      ]);
    });
  });

  group('ChatMessage.format', () {
    test('đọc từ payload, thu hồi thì mất định dạng', () {
      final message = ChatMessage.fromJson({
        'id': 'm1',
        'from': 'a',
        'to': 'b',
        'text': 'abc',
        'ts': 1,
        'format': {
          'v': 1,
          'spans': [
            {'s': 0, 'e': 3, 'b': true},
          ],
        },
      });

      expect(message.format, isNotNull);
      expect(message.copyWith(isRecalled: true).format, isNull);
    });

    test('tin có format giữ nguyên dấu thô ở dòng xem trước', () {
      final withFormat = ChatMessage.fromJson({
        'id': 'm1',
        'from': 'a',
        'to': 'b',
        'text': 'Gõ *abc*',
        'ts': 1,
        'format': {'v': 1},
      });
      final legacy = ChatMessage.fromJson({
        'id': 'm2',
        'from': 'a',
        'to': 'b',
        'text': 'Gõ *abc*',
        'ts': 1,
      });

      expect(withFormat.previewSnippet, 'Gõ *abc*');
      expect(legacy.previewSnippet, 'Gõ abc');
    });
  });
}
