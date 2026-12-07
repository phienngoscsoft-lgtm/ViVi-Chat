import 'package:chat_frontend/data/models/message.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tin nào hiện được mục "Lưu về máy" — nguồn sự thật cho cả menu chuột phải
/// (web/desktop) lẫn lưới hành động (mobile).
///
/// Điều kiện chỉ có một: tin còn nguyên và có tệp đính kèm thật. Sticker,
/// danh thiếp, bình chọn… không có tệp nguồn nên bày mục này ra chỉ dẫn tới
/// một thao tác chắc chắn không làm được gì.
void main() {
  ChatMessage messageOf({
    required String contentType,
    Attachment? attachment,
    bool isRecalled = false,
  }) => ChatMessage(
    id: 'm1',
    from: 'u1',
    to: 'u2',
    text: 'nội dung',
    ts: 1700000000000,
    contentType: contentType,
    attachment: attachment,
    isRecalled: isRecalled,
  );

  const imageAttachment = Attachment(
    id: 'att-1',
    url: 'https://cdn.example.com/anh.png',
    mime: 'image/png',
    size: 1024,
    name: 'anh.png',
  );

  group('ChatMessage.isDownloadable', () {
    test('Tin ảnh có đính kèm → tải về được', () {
      expect(
        messageOf(
          contentType: 'image',
          attachment: imageAttachment,
        ).isDownloadable,
        isTrue,
      );
    });

    test('Tin tệp có đính kèm → tải về được', () {
      const fileAttachment = Attachment(
        id: 'att-2',
        url: 'https://cdn.example.com/bao-cao.pdf',
        mime: 'application/pdf',
        size: 2048,
        name: 'bao-cao.pdf',
      );
      expect(
        messageOf(
          contentType: 'file',
          attachment: fileAttachment,
        ).isDownloadable,
        isTrue,
      );
    });

    test('Tin chữ thuần → không có gì để tải', () {
      expect(messageOf(contentType: 'text').isDownloadable, isFalse);
    });

    test('Tin đã thu hồi → không tải được dù còn metadata đính kèm', () {
      expect(
        messageOf(
          contentType: 'image',
          attachment: imageAttachment,
          isRecalled: true,
        ).isDownloadable,
        isFalse,
      );
    });
  });
}
