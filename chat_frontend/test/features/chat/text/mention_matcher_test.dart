import 'package:chat_frontend/features/chat/text/mention_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('textMentionsName — khớp đúng ranh giới từ', () {
    test('Tên đứng riêng có @ ở đầu → khớp', () {
      expect(textMentionsName('chào @An nhé', 'An'), isTrue);
    });

    test('@ ở đầu chuỗi → khớp', () {
      expect(textMentionsName('@An ơi', 'An'), isTrue);
    });

    test('Theo sau bởi dấu câu (không phải ký tự tên) → khớp', () {
      expect(textMentionsName('gọi @An!', 'An'), isTrue);
    });

    test('Không phân biệt hoa thường', () {
      expect(textMentionsName('chào @AN', 'an'), isTrue);
    });

    test('Tên có khoảng trắng → khớp linh hoạt số lượng space', () {
      expect(textMentionsName('hỏi @Nguyễn  Văn A đi', 'Nguyễn Văn A'), isTrue);
    });
  });

  group('textMentionsName — chống false-positive (điểm yếu cũ)', () {
    test(
      'Tên chỉ là tiền tố của tên dài hơn → KHÔNG khớp (@An trong @Ana)',
      () {
        expect(textMentionsName('@Ana ơi', 'An'), isFalse);
      },
    );

    test('@ nằm giữa từ / email → KHÔNG khớp (a@an.com)', () {
      expect(textMentionsName('email a@an.com', 'an'), isFalse);
    });

    test('Ký tự tên liền ngay trước @ → KHÔNG khớp', () {
      expect(textMentionsName('x@An', 'An'), isFalse);
    });

    test('Chuỗi con giữa từ không có @ → KHÔNG khớp', () {
      expect(textMentionsName('banana', 'an'), isFalse);
    });

    test('Tên rỗng → KHÔNG khớp', () {
      expect(textMentionsName('@An', ''), isFalse);
    });

    test('Text rỗng → KHÔNG khớp', () {
      expect(textMentionsName('', 'An'), isFalse);
    });
  });

  group('textMentionsName — @all (dùng cho nhắc cả nhóm)', () {
    test('@all khớp', () {
      expect(textMentionsName('nghe đây @all', 'all'), isTrue);
    });

    test('@allen KHÔNG bị nhận nhầm là @all', () {
      expect(textMentionsName('@allen chào', 'all'), isFalse);
    });
  });
}
