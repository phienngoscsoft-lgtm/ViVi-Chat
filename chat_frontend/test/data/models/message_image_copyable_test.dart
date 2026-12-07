import 'package:chat_frontend/data/models/message.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tin nào hiện được mục "Copy hình ảnh" — nguồn sự thật cho cả menu chuột
/// phải (web/desktop) lẫn lưới hành động (mobile).
///
/// Hẹp hơn "Lưu về máy": clipboard nhận được *nội dung ảnh*, còn video và tệp
/// thường thì không, nên chỉ đính kèm ảnh mới bày mục này ra.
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

  group('ChatMessage.hasCopyableText', () {
    test('Tin chữ → có chữ để chép', () {
      expect(messageOf(contentType: 'text').hasCopyableText, isTrue);
    });

    test('Ảnh có lời nhắn kèm → vẫn chép được caption', () {
      expect(
        messageOf(
          contentType: 'image',
          attachment: imageAttachment,
        ).hasCopyableText,
        isTrue,
      );
    });

    test('Ảnh gửi trần (text rỗng) → không có gì để chép', () {
      final bareImage = ChatMessage(
        id: 'm2',
        from: 'u1',
        to: 'u2',
        text: '',
        ts: 1700000000000,
        contentType: 'image',
        attachment: imageAttachment,
      );

      expect(bareImage.hasCopyableText, isFalse);
    });

    test('Text chỉ có khoảng trắng → coi như rỗng', () {
      final blank = ChatMessage(
        id: 'm3',
        from: 'u1',
        to: 'u2',
        text: '   \n ',
        ts: 1700000000000,
      );

      expect(blank.hasCopyableText, isFalse);
    });

    test('Tin đã thu hồi → nội dung đã bị gỡ, không chép', () {
      expect(
        messageOf(contentType: 'text', isRecalled: true).hasCopyableText,
        isFalse,
      );
    });
  });

  group('ChatMessage.isImageCopyable', () {
    test('Tin ảnh còn nguyên → copy được', () {
      expect(
        messageOf(
          contentType: 'image',
          attachment: imageAttachment,
        ).isImageCopyable,
        isTrue,
      );
    });

    test('Ảnh động GIF → vẫn copy được (bên nhận lấy khung đầu)', () {
      const gifAttachment = Attachment(
        id: 'att-gif',
        url: 'https://cdn.example.com/vui.gif',
        mime: 'image/gif',
        size: 4096,
        name: 'vui.gif',
      );
      expect(
        messageOf(
          contentType: 'image',
          attachment: gifAttachment,
        ).isImageCopyable,
        isTrue,
      );
    });

    test('Tin video → không copy được (clipboard chỉ nhận ảnh)', () {
      const videoAttachment = Attachment(
        id: 'att-2',
        url: 'https://cdn.example.com/clip.mp4',
        mime: 'video/mp4',
        size: 999999,
        name: 'clip.mp4',
      );
      expect(
        messageOf(
          contentType: 'video',
          attachment: videoAttachment,
        ).isImageCopyable,
        isFalse,
      );
    });

    test('Tin tệp PDF → không copy được', () {
      const fileAttachment = Attachment(
        id: 'att-3',
        url: 'https://cdn.example.com/bao-cao.pdf',
        mime: 'application/pdf',
        size: 2048,
        name: 'bao-cao.pdf',
      );
      expect(
        messageOf(
          contentType: 'file',
          attachment: fileAttachment,
        ).isImageCopyable,
        isFalse,
      );
    });

    test('Tin chữ thuần → không có ảnh để copy', () {
      expect(messageOf(contentType: 'text').isImageCopyable, isFalse);
    });

    test('Tin ảnh đã thu hồi → không copy được dù còn metadata đính kèm', () {
      expect(
        messageOf(
          contentType: 'image',
          attachment: imageAttachment,
          isRecalled: true,
        ).isImageCopyable,
        isFalse,
      );
    });
  });
}
