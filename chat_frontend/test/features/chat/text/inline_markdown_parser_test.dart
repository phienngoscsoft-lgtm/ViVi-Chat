import 'package:chat_frontend/features/chat/emoji/chomp_emoticon.dart';
import 'package:chat_frontend/features/chat/text/inline_markdown_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const base = TextStyle(fontSize: 14.5, color: Color(0xFF000000));

  /// Helper: trả danh sách (text, style-key) để assertion đơn giản.
  /// style-key: 'plain' | 'bold' | 'italic' | 'strike' | 'code' | 'link'.
  List<(String, String)> decode(List<InlineSpan> spans) {
    String keyOf(TextStyle? s) {
      if (s == null) return 'plain';
      if (s.fontWeight == FontWeight.bold) return 'bold';
      if (s.fontWeight == FontWeight.w600) return 'mention';
      if (s.fontStyle == FontStyle.italic) return 'italic';
      if (s.decoration == TextDecoration.lineThrough) return 'strike';
      if (s.fontFamily == 'monospace') return 'code';
      if (s.decoration == TextDecoration.underline) return 'link';
      return 'plain';
    }

    return [
      for (final s in spans)
        if (s is TextSpan) (s.text ?? '', keyOf(s.style)),
    ];
  }

  group('Cơ bản — 1 marker', () {
    test('*bold* đơn giản → 1 span bold', () {
      final spans = parseInlineMarkdown('*xin chào*', base: base);
      expect(decode(spans), [('xin chào', 'bold')]);
    });

    test('_italic_ → 1 span italic', () {
      final spans = parseInlineMarkdown('_nhấn mạnh_', base: base);
      expect(decode(spans), [('nhấn mạnh', 'italic')]);
    });

    test('~strike~ → 1 span gạch ngang', () {
      final spans = parseInlineMarkdown('~xoá đi~', base: base);
      expect(decode(spans), [('xoá đi', 'strike')]);
    });

    test('`code` → 1 span monospace', () {
      final spans = parseInlineMarkdown('`println()`', base: base);
      expect(decode(spans), [('println()', 'code')]);
    });
  });

  group('Hỗn hợp text + marker', () {
    test('plain + bold + plain', () {
      final spans = parseInlineMarkdown('Đây là *quan trọng* nhé', base: base);
      expect(decode(spans), [
        ('Đây là ', 'plain'),
        ('quan trọng', 'bold'),
        (' nhé', 'plain'),
      ]);
    });

    test('Nhiều marker khác nhau trong cùng câu', () {
      final spans = parseInlineMarkdown('*a* và _b_ rồi ~c~', base: base);
      expect(decode(spans), [
        ('a', 'bold'),
        (' và ', 'plain'),
        ('b', 'italic'),
        (' rồi ', 'plain'),
        ('c', 'strike'),
      ]);
    });
  });

  group('Không match (giữ plain) — chống false positive', () {
    test('Marker không đóng → plain', () {
      final spans = parseInlineMarkdown('không *kết thúc đâu', base: base);
      expect(decode(spans), [('không *kết thúc đâu', 'plain')]);
    });

    test('Whitespace ngay sau open → không match', () {
      final spans = parseInlineMarkdown('* không *', base: base);
      expect(decode(spans), [('* không *', 'plain')]);
    });

    test('Whitespace ngay trước close → không match', () {
      final spans = parseInlineMarkdown('*hỏng *', base: base);
      expect(decode(spans), [('*hỏng *', 'plain')]);
    });

    test('Marker xuyên xuống dòng → không match', () {
      final spans = parseInlineMarkdown('*đầu\ncuối*', base: base);
      expect(decode(spans), [('*đầu\ncuối*', 'plain')]);
    });
  });

  group('Ranh giới từ — dấu nằm giữa từ không phải dấu định dạng', () {
    test('Tên có gạch dưới NGO_VAN_PHIEN → giữ nguyên, không nghiêng', () {
      final spans = parseInlineMarkdown('NGO_VAN_PHIEN', base: base);
      expect(decode(spans), [('NGO_VAN_PHIEN', 'plain')]);
    });

    test('Biến môi trường APNS_KEY_ID=abc → giữ đủ gạch dưới', () {
      final spans = parseInlineMarkdown('APNS_KEY_ID=ABC123DEF4', base: base);
      expect(decode(spans), [('APNS_KEY_ID=ABC123DEF4', 'plain')]);
    });

    test('Từ tiếng Việt có dấu dính gạch dưới → giữ nguyên', () {
      final spans = parseInlineMarkdown('tên_biến_dài', base: base);
      expect(decode(spans), [('tên_biến_dài', 'plain')]);
    });

    test('Từ tiếng Việt dạng NFD (dấu tổ hợp) dính gạch dưới → giữ nguyên', () {
      final nfdName = toNfd('từ_khoá_dài');
      final spans = parseInlineMarkdown(nfdName, base: base);
      expect(decode(spans), [(nfdName, 'plain')]);
    });

    test('Gạch dưới kép __init__ → giữ nguyên', () {
      final spans = parseInlineMarkdown('__init__', base: base);
      expect(decode(spans), [('__init__', 'plain')]);
    });

    test('Phép tính 2*3*4 → không đậm, giữ đủ dấu sao', () {
      final spans = parseInlineMarkdown('2*3*4', base: base);
      expect(decode(spans), [('2*3*4', 'plain')]);
    });

    test('Dấu ngã giữa từ a~b~c → không gạch ngang', () {
      final spans = parseInlineMarkdown('a~b~c', base: base);
      expect(decode(spans), [('a~b~c', 'plain')]);
    });

    test(
      'Tên có gạch dưới đứng cạnh định dạng thật → chỉ ăn định dạng thật',
      () {
        final spans = parseInlineMarkdown(
          'snake_case và _nghiêng_',
          base: base,
        );
        expect(decode(spans), [
          ('snake_case và ', 'plain'),
          ('nghiêng', 'italic'),
        ]);
      },
    );

    test('Tên có gạch dưới bên trong *…* → đậm, gạch dưới còn nguyên', () {
      final spans = parseInlineMarkdown('*MY_VAR_NAME*', base: base);
      expect(decode(spans), [('MY_VAR_NAME', 'bold')]);
    });

    test('Dấu câu sát cặp dấu → vẫn định dạng', () {
      final spans = parseInlineMarkdown('(_nghiêng_), *đậm*.', base: base);
      expect(decode(spans), [
        ('(', 'plain'),
        ('nghiêng', 'italic'),
        ('), ', 'plain'),
        ('đậm', 'bold'),
        ('.', 'plain'),
      ]);
    });
  });

  group('Link', () {
    test('URL đơn → 1 span link', () {
      final spans = parseInlineMarkdown('Xem https://abc.com đi', base: base);
      expect(decode(spans), [
        ('Xem ', 'plain'),
        ('https://abc.com', 'link'),
        (' đi', 'plain'),
      ]);
    });

    test('http (không phải https) → vẫn link', () {
      final spans = parseInlineMarkdown('http://x.io', base: base);
      expect(decode(spans), [('http://x.io', 'link')]);
    });
  });

  group('Ưu tiên code', () {
    test('Trong `...` không apply markdown khác', () {
      final spans = parseInlineMarkdown(r'`a *b* c`', base: base);
      expect(decode(spans), [('a *b* c', 'code')]);
    });
  });

  group('Mention — chỉ highlight thành viên thật + preset', () {
    test('Tên thành viên được truyền → highlight', () {
      final spans = parseInlineMarkdown(
        'chào @An nhé',
        base: base,
        mentionNames: const ['An'],
      );
      expect(decode(spans), [
        ('chào ', 'plain'),
        ('@An', 'mention'),
        (' nhé', 'plain'),
      ]);
    });

    test('@All (preset) luôn highlight trong nhóm', () {
      final spans = parseInlineMarkdown(
        '@All họp nào',
        base: base,
        mentionNames: const ['An'],
      );
      expect(decode(spans), [('@All', 'mention'), (' họp nào', 'plain')]);
    });

    test('@từ không phải thành viên → KHÔNG highlight (giữ plain)', () {
      final spans = parseInlineMarkdown(
        'email a@b.com nhé',
        base: base,
        mentionNames: const ['An'],
      );
      expect(decode(spans), [('email a@b.com nhé', 'plain')]);
    });

    test('Danh sách rỗng (DM) → không highlight @từ bừa bãi', () {
      final spans = parseInlineMarkdown('gửi @random đi', base: base);
      expect(decode(spans), [('gửi @random đi', 'plain')]);
    });

    test('@All KHÔNG khớp nhầm trong @Allen', () {
      final spans = parseInlineMarkdown(
        '@Allen ơi',
        base: base,
        mentionNames: const [],
      );
      expect(decode(spans), [('@Allen ơi', 'plain')]);
    });

    test('Tên ngắn không ăn nhầm phần đầu tên dài (@An vs @Ana)', () {
      final spans = parseInlineMarkdown(
        '@Ana ơi',
        base: base,
        mentionNames: const ['An', 'Ana'],
      );
      expect(decode(spans), [('@Ana', 'mention'), (' ơi', 'plain')]);
    });
  });

  group('Định dạng lồng nhau — kết hợp nhiều marker', () {
    /// Trả (text, các style đang bật nối bằng `+` theo thứ tự cố định) — khác
    /// [decode] ở chỗ liệt kê ĐỦ mọi định dạng của một span, cần cho các ca
    /// lồng nhau. Dùng String thay Set để record so sánh được bằng `==`.
    List<(String, String)> decodeCombined(List<InlineSpan> spans) {
      String keysOf(TextStyle? style) {
        final keys = [
          if (style?.fontWeight == FontWeight.bold) 'bold',
          if (style?.fontStyle == FontStyle.italic) 'italic',
          if (style?.decoration == TextDecoration.lineThrough) 'strike',
          if (style?.fontFamily == 'monospace') 'code',
        ];
        return keys.isEmpty ? 'plain' : keys.join('+');
      }

      return [
        for (final s in spans)
          if (s is TextSpan) (s.text ?? '', keysOf(s.style)),
      ];
    }

    test('*_a_* → vừa đậm vừa nghiêng, không lộ dấu phân cách', () {
      final spans = parseInlineMarkdown('*_đúng v_*', base: base);
      expect(decodeCombined(spans), [('đúng v', 'bold+italic')]);
    });

    test('_*a*_ → thứ tự lồng ngược lại vẫn ra cùng kết quả', () {
      final spans = parseInlineMarkdown('_*đúng v*_', base: base);
      expect(decodeCombined(spans), [('đúng v', 'bold+italic')]);
    });

    test('*~a~* → đậm + gạch ngang', () {
      final spans = parseInlineMarkdown('*~bỏ đi~*', base: base);
      expect(decodeCombined(spans), [('bỏ đi', 'bold+strike')]);
    });

    test('3 tầng *_~a~_* → đậm + nghiêng + gạch ngang', () {
      final spans = parseInlineMarkdown('*_~cả ba~_*', base: base);
      expect(decodeCombined(spans), [('cả ba', 'bold+italic+strike')]);
    });

    test('Lồng một phần: *đậm _và nghiêng_ tiếp*', () {
      final spans = parseInlineMarkdown('*đậm _và nghiêng_ tiếp*', base: base);
      expect(decodeCombined(spans), [
        ('đậm ', 'bold'),
        ('và nghiêng', 'bold+italic'),
        (' tiếp', 'bold'),
      ]);
    });

    test('Style ngoài cùng vẫn kế thừa từ base', () {
      final spans = parseInlineMarkdown('*_a_*', base: base);
      final style = (spans.single as TextSpan).style!;
      expect(style.fontSize, base.fontSize);
      expect(style.color, base.color);
    });

    test('Trong `code` không đệ quy — giữ nguyên văn dấu lồng', () {
      final spans = parseInlineMarkdown('`*_a_*`', base: base);
      expect(decodeCombined(spans), [('*_a_*', 'code')]);
    });

    test('Mention bên trong *…* → giữ highlight và thêm đậm', () {
      final spans = parseInlineMarkdown(
        '*chào @An nhé*',
        base: base,
        mentionNames: const ['An'],
      );
      final mentionSpan = spans[1] as TextSpan;
      expect(mentionSpan.text, '@An');
      expect(mentionSpan.style!.color, isNot(base.color));
      expect(
        (spans.first as TextSpan).style!.fontWeight,
        FontWeight.bold,
        reason: 'phần text quanh mention vẫn phải đậm',
      );
    });

    test('Marker trong không đóng → chỉ ăn marker ngoài, giữ nguyên văn', () {
      final spans = parseInlineMarkdown('*đậm _hụt*', base: base);
      expect(decodeCombined(spans), [('đậm _hụt', 'bold')]);
    });
  });

  group('Edge case', () {
    test('Chuỗi rỗng → list rỗng', () {
      expect(parseInlineMarkdown('', base: base), isEmpty);
    });

    test('Plain text không marker', () {
      final spans = parseInlineMarkdown('chỉ là text thường', base: base);
      expect(decode(spans), [('chỉ là text thường', 'plain')]);
    });

    test('1 ký tự giữa marker: *a*', () {
      final spans = parseInlineMarkdown('*a*', base: base);
      expect(decode(spans), [('a', 'bold')]);
    });
  });

  group('Emoticon `:v` — vẽ thành biểu tượng tự vẽ', () {
    bool isChompIcon(InlineSpan span) =>
        span is WidgetSpan && span.child is ChompEmoticon;

    test('`:v` đứng riêng → chữ trước nó + biểu tượng', () {
      final spans = parseInlineMarkdown('haha :v', base: base);
      expect(decode(spans), [('haha ', 'plain')]);
      expect(isChompIcon(spans.last), isTrue);
    });

    test('`:V` viết hoa cũng là biểu tượng', () {
      final spans = parseInlineMarkdown(':V', base: base);
      expect(spans.where(isChompIcon), hasLength(1));
    });

    test('Biểu tượng to theo cỡ chữ của dòng', () {
      final spans = parseInlineMarkdown(':v', base: base);
      final icon = (spans.single as WidgetSpan).child as ChompEmoticon;
      expect(icon.size, closeTo(base.fontSize! * 1.2, 0.001));
    });

    test('`abc:v`, `:vv`, trong `code` → giữ nguyên chữ', () {
      for (final text in ['abc:v', ':vv', '`:v`']) {
        final spans = parseInlineMarkdown(text, base: base);
        expect(spans.where(isChompIcon), isEmpty, reason: 'tin "$text"');
      }
    });

    test('`:v` trong *đậm* vẫn là biểu tượng', () {
      final spans = parseInlineMarkdown('*:v*', base: base);
      expect(spans.where(isChompIcon), hasLength(1));
    });
  });
}
