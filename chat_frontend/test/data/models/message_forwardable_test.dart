import 'package:chat_frontend/data/models/message.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tin nào được phép chuyển tiếp — nguồn sự thật cho việc ẩn/hiện mục "Chia sẻ"
/// ở menu tin nhắn, nút chia sẻ khi rê chuột và lọc batch khi chọn nhiều tin.
///
/// Backend từ chối nhắc hẹn bằng `FORWARD_NOT_SUPPORTED`, nên client phải khớp:
/// không bày ra lối đi chắc chắn lỗi.
void main() {
  ChatMessage messageOf({
    required String contentType,
    bool isRecalled = false,
  }) => ChatMessage(
    id: 'm1',
    from: 'u1',
    to: 'u2',
    text: 'nội dung',
    ts: 1700000000000,
    contentType: contentType,
    isRecalled: isRecalled,
  );

  group('ChatMessage.isForwardable', () {
    test('Tin nhắc hẹn → không chuyển tiếp được', () {
      expect(messageOf(contentType: 'appointment').isForwardable, isFalse);
    });

    test('Tin đã thu hồi → không chuyển tiếp được', () {
      expect(
        messageOf(contentType: 'text', isRecalled: true).isForwardable,
        isFalse,
      );
    });

    test('Tin thường, ảnh, bình chọn → chuyển tiếp được', () {
      expect(messageOf(contentType: 'text').isForwardable, isTrue);
      expect(messageOf(contentType: 'image').isForwardable, isTrue);
      // Bình chọn chia sẻ được: tin đích trỏ về bình chọn gốc, chỉ để xem.
      expect(messageOf(contentType: 'poll').isForwardable, isTrue);
    });
  });
}
