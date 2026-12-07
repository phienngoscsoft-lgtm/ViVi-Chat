import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('contentTypeSnippet — nhãn preview cho tin không có text', () {
    test('Mỗi loại nội dung có nhãn tiếng Việt riêng', () {
      expect(contentTypeSnippet('image'), '[Hình ảnh]');
      expect(contentTypeSnippet('video'), '[Video]');
      expect(contentTypeSnippet('file'), '[Tài liệu]');
      expect(contentTypeSnippet('audio'), '[Tin nhắn thoại]');
      expect(contentTypeSnippet('sticker'), '[Sticker]');
      expect(contentTypeSnippet('contact'), '[Danh thiếp]');
      expect(contentTypeSnippet('location'), '[Vị trí]');
      expect(contentTypeSnippet('poll'), '[Bình chọn]');
      expect(contentTypeSnippet('appointment'), '[Lịch hẹn]');
    });

    test('Loại chưa biết → nhãn chung [Phương tiện]', () {
      expect(contentTypeSnippet('text'), '[Phương tiện]');
      expect(contentTypeSnippet('something_new'), '[Phương tiện]');
    });

    test(
      'File có tên → hiển thị "[Tài liệu] tên_file" (giữ nhãn, kèm tên)',
      () {
        expect(
          contentTypeSnippet('file', fileName: 'a.pdf'),
          '[Tài liệu] a.pdf',
        );
      },
    );

    test('File tên rỗng/chỉ khoảng trắng → fallback [Tài liệu]', () {
      expect(contentTypeSnippet('file', fileName: ''), '[Tài liệu]');
      expect(contentTypeSnippet('file', fileName: '   '), '[Tài liệu]');
      expect(contentTypeSnippet('file'), '[Tài liệu]');
    });

    test('Ảnh dù có fileName → vẫn dùng nhãn [Hình ảnh]', () {
      expect(
        contentTypeSnippet('image', fileName: 'IMG_2381.jpg'),
        '[Hình ảnh]',
      );
    });

    test('File tên quá dài → có nhãn, rút gọn nhưng giữ đuôi mở rộng', () {
      const longName =
          'bao_cao_tai_chinh_quy_4_nam_2025_ban_cuoi_cung_da_duyet.xlsx';
      final snippet = contentTypeSnippet('file', fileName: longName);
      expect(snippet, startsWith('[Tài liệu] '));
      expect(snippet, contains('…'));
      expect(snippet, endsWith('.xlsx'));
    });
  });

  group('ChatMessage.previewSnippet — bóc dấu định dạng', () {
    ChatMessage messageWithText(String text) => ChatMessage(
      id: 'm1',
      from: 'u1',
      to: 'u2',
      text: text,
      ts: 1700000000000,
      contentType: 'text',
    );

    test('Đậm lồng nghiêng → chỉ còn nội dung, không lộ dấu', () {
      expect(messageWithText('*_xin chào_*').previewSnippet, 'xin chào');
    });

    test('Định dạng giữa câu → text quanh nó giữ nguyên', () {
      expect(
        messageWithText('báo cáo *quan trọng* nhé').previewSnippet,
        'báo cáo quan trọng nhé',
      );
    });

    test('Text không có dấu định dạng → nguyên vẹn', () {
      expect(
        messageWithText('gửi lúc 9h nhé').previewSnippet,
        'gửi lúc 9h nhé',
      );
    });

    test('Tin không có text → vẫn dựng nhãn theo loại như cũ', () {
      final sticker = ChatMessage(
        id: 'm1',
        from: 'u1',
        to: 'u2',
        text: '',
        ts: 1700000000000,
        contentType: 'sticker',
      );
      expect(sticker.previewSnippet, '[Sticker]');
    });
  });

  group('LastMessagePreview — parse contentType từ server', () {
    test('fromJson đọc contentType', () {
      final p = LastMessagePreview.fromJson({
        'id': 'm_1',
        'text': '',
        'contentType': 'sticker',
        'ts': 1000,
        'senderIsMe': false,
      });
      expect(p.contentType, 'sticker');
    });

    test(
      'fromJson thiếu contentType → default "text" (backward-compat cache cũ)',
      () {
        final p = LastMessagePreview.fromJson({
          'id': 'm_1',
          'text': 'xin chào',
          'ts': 1000,
          'senderIsMe': false,
        });
        expect(p.contentType, 'text');
      },
    );

    test('Roundtrip toJson giữ contentType', () {
      const p = LastMessagePreview(
        id: 'm_1',
        text: '',
        contentType: 'contact',
        ts: 42,
        senderIsMe: true,
      );
      expect(p.toJson()['contentType'], 'contact');
    });
  });

  group('LastMessagePreview.displayText — nguồn hiển thị trong danh sách', () {
    test('Tin có text → hiển thị nguyên text', () {
      const p = LastMessagePreview(
        id: 'm_1',
        text: 'Hẹn gặp lại nhé',
        contentType: 'text',
        ts: 1,
        senderIsMe: false,
      );
      expect(p.displayText, 'Hẹn gặp lại nhé');
    });

    test('Sticker không text → dựng nhãn [Sticker] (không còn trống)', () {
      const p = LastMessagePreview(
        id: 'm_1',
        text: '',
        contentType: 'sticker',
        ts: 1,
        senderIsMe: false,
      );
      expect(p.displayText, '[Sticker]');
    });

    test('Danh thiếp không text → [Danh thiếp]', () {
      const p = LastMessagePreview(
        id: 'm_1',
        text: '',
        contentType: 'contact',
        ts: 1,
        senderIsMe: false,
      );
      expect(p.displayText, '[Danh thiếp]');
    });

    test('Ảnh có caption → ưu tiên caption thay vì [Hình ảnh]', () {
      const p = LastMessagePreview(
        id: 'm_1',
        text: 'Ảnh cưới 📸',
        contentType: 'image',
        ts: 1,
        senderIsMe: false,
      );
      expect(p.displayText, 'Ảnh cưới 📸');
    });
  });
}
