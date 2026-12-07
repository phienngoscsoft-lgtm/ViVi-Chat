import 'package:chat_frontend/data/models/message.dart';
import 'package:flutter_test/flutter_test.dart';

/// `ChatMessage.isRecallable` quyết định có hiện nút "Thu hồi" hay không, và
/// phải khớp với `RecallService.NON_RECALLABLE_CONTENT_TYPES` của backend —
/// lệch nhau thì user bấm được nút rồi nhận 409 RECALL_NOT_ALLOWED.
void main() {
  ChatMessage message({
    required String contentType,
    bool isRecalled = false,
    int? ts,
  }) => ChatMessage(
    id: 'm_1',
    from: 'u_alice',
    to: 'c_room1',
    text: 'nội dung',
    ts: ts ?? DateTime.now().millisecondsSinceEpoch,
    contentType: contentType,
    isRecalled: isRecalled,
  );

  group('ChatMessage.isRecallable', () {
    test(
      'Tin thường (text, ảnh, file, sticker…) → menu thu hồi hiển thị được',
      () {
        for (final type in [
          'text',
          'image',
          'video',
          'file',
          'audio',
          'sticker',
          'contact',
          'location',
        ]) {
          expect(
            message(contentType: type).isRecallable,
            isTrue,
            reason: 'tin loại "$type" phải hiện nút thu hồi',
          );
        }
      },
    );

    test('Tin hệ thống và lịch sử cuộc gọi → KHÔNG hiện menu thu hồi', () {
      expect(message(contentType: 'system').isRecallable, isFalse);
      expect(message(contentType: 'call').isRecallable, isFalse);
    });

    test('Bình chọn và nhắc hẹn → KHÔNG hiện menu thu hồi', () {
      expect(message(contentType: 'poll').isRecallable, isFalse);
      expect(message(contentType: 'appointment').isRecallable, isFalse);
    });

    test('Tin đã thu hồi → không hiện menu thu hồi', () {
      expect(
        message(contentType: 'text', isRecalled: true).isRecallable,
        isFalse,
      );
    });

    test('isOlderThan24Hours kiểm tra chính xác mốc 24 giờ', () {
      final recentTs = DateTime.now().millisecondsSinceEpoch;
      final oldTs = DateTime.now()
          .subtract(const Duration(hours: 25))
          .millisecondsSinceEpoch;

      expect(
        message(contentType: 'text', ts: recentTs).isOlderThan24Hours,
        isFalse,
      );
      expect(
        message(contentType: 'text', ts: oldTs).isOlderThan24Hours,
        isTrue,
      );
    });
  });
}
