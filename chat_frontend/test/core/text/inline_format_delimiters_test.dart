import 'package:chat_frontend/core/text/inline_format_delimiters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('stripInlineMarkdown — bóc dấu cho văn bản thuần', () {
    test('*_a_* → chỉ còn nội dung, không lộ dấu', () {
      expect(stripInlineMarkdown('*_xin chào_*'), 'xin chào');
    });

    test('Ba tầng *_~a~_* → bóc hết mọi tầng', () {
      expect(stripInlineMarkdown('*_~cả ba~_*'), 'cả ba');
    });

    test('Từng loại dấu đơn lẻ đều được bóc', () {
      expect(stripInlineMarkdown('*đậm*'), 'đậm');
      expect(stripInlineMarkdown('_nghiêng_'), 'nghiêng');
      expect(stripInlineMarkdown('~gạch~'), 'gạch');
      expect(stripInlineMarkdown('`code`'), 'code');
    });

    test('Định dạng giữa câu → text quanh nó giữ nguyên', () {
      expect(
        stripInlineMarkdown('báo cáo *quan trọng* nhé'),
        'báo cáo quan trọng nhé',
      );
    });

    test('Dấu không đóng → giữ nguyên văn, không cắt xén', () {
      expect(stripInlineMarkdown('giá 5*3 và a_b'), 'giá 5*3 và a_b');
    });

    test('Dấu nằm giữa từ → không phải dấu định dạng, giữ nguyên văn', () {
      expect(stripInlineMarkdown('NGO_VAN_PHIEN'), 'NGO_VAN_PHIEN');
      expect(stripInlineMarkdown('APNS_KEY_ID=abc'), 'APNS_KEY_ID=abc');
      expect(stripInlineMarkdown('tên_biến_dài'), 'tên_biến_dài');
      expect(stripInlineMarkdown('2*3*4'), '2*3*4');
      expect(stripInlineMarkdown('a~b~c'), 'a~b~c');
    });

    test('Tên có gạch dưới bên trong *…* → chỉ bóc dấu ngoài', () {
      expect(stripInlineMarkdown('*MY_VAR_NAME*'), 'MY_VAR_NAME');
    });

    test('Text thường → trả nguyên vẹn', () {
      expect(stripInlineMarkdown('gửi lúc 9h nhé'), 'gửi lúc 9h nhé');
    });

    test('Chuỗi rỗng → chuỗi rỗng', () {
      expect(stripInlineMarkdown(''), '');
    });

    test('Mention và link giữ nguyên — không phải dấu định dạng', () {
      expect(
        stripInlineMarkdown('@An xem https://abc.com nhé'),
        '@An xem https://abc.com nhé',
      );
    });
  });
}
