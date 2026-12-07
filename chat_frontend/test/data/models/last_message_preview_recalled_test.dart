import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tin đã thu hồi bị wipe `text` nhưng giữ nguyên `contentType`, nên nếu dòng
/// preview chỉ nhìn hai field đó thì danh sách hội thoại sẽ khoe "[Hình ảnh]"
/// cho một tin không còn nội dung.
void main() {
  LastMessagePreview preview({
    String text = '',
    String contentType = 'text',
    bool recalled = false,
  }) => LastMessagePreview(
    id: 'm_1',
    text: text,
    contentType: contentType,
    ts: 1779006217698,
    senderIsMe: false,
    recalled: recalled,
  );

  group('LastMessagePreview.displayText', () {
    test(
      'Tin ảnh đã thu hồi → "Tin nhắn đã được thu hồi", KHÔNG phải [Hình ảnh]',
      () {
        expect(
          preview(contentType: 'image', recalled: true).displayText,
          'Tin nhắn đã được thu hồi',
        );
      },
    );

    test('Tin text đã thu hồi → placeholder thay vì dòng trống', () {
      expect(preview(recalled: true).displayText, 'Tin nhắn đã được thu hồi');
    });

    test(
      'Chưa thu hồi → giữ nguyên hành vi cũ (text, rồi tới nhãn theo loại)',
      () {
        expect(preview(text: 'chào bạn').displayText, 'chào bạn');
        expect(preview(contentType: 'image').displayText, '[Hình ảnh]');
        expect(preview().displayText, '');
      },
    );

    test(
      'Parse JSON thiếu cờ recalled → mặc định false (dữ liệu cache cũ)',
      () {
        final parsed = LastMessagePreview.fromJson({
          'id': 'm_1',
          'text': 'xin chào',
          'contentType': 'text',
          'ts': 1779006217698,
          'senderIsMe': false,
        });
        expect(parsed.recalled, isFalse);
      },
    );

    test('Roundtrip JSON giữ cờ recalled', () {
      final parsed = LastMessagePreview.fromJson(
        preview(contentType: 'image', recalled: true).toJson(),
      );
      expect(parsed.recalled, isTrue);
      expect(parsed.displayText, 'Tin nhắn đã được thu hồi');
    });
  });
}
