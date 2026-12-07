import 'package:chat_frontend/data/models/attachment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Attachment.fromJson', () {
    test('Parse full payload có đủ width/height/durationMs', () {
      final a = Attachment.fromJson({
        'url': 'http://localhost:9000/chat-attachments/img/2026/05/abc.jpg',
        'mime': 'image/jpeg',
        'size': 12345,
        'name': 'photo.jpg',
        'width': 1280,
        'height': 720,
        'durationMs': null,
      });
      expect(a.url, contains('img/2026/05/abc.jpg'));
      expect(a.mime, 'image/jpeg');
      expect(a.size, 12345);
      expect(a.name, 'photo.jpg');
      expect(a.width, 1280);
      expect(a.height, 720);
      expect(a.durationMs, isNull);
    });

    test('Parse minimal: thiếu width/height vẫn ok', () {
      final a = Attachment.fromJson({
        'url': 'http://x/y.mp4',
        'mime': 'video/mp4',
        'size': 1024,
      });
      expect(a.isVideo, true);
      expect(a.width, isNull);
      expect(a.aspectRatio, isNull);
    });
  });

  group('Aspect ratio & kind helpers', () {
    test('Image 16:9 → aspectRatio ≈ 1.78', () {
      final a = Attachment(
        url: 'x',
        mime: 'image/png',
        size: 0,
        width: 1920,
        height: 1080,
      );
      expect(a.isImage, true);
      expect(a.isVideo, false);
      expect(a.aspectRatio, closeTo(1920 / 1080, 1e-6));
    });

    test('Video mime → isVideo=true', () {
      final a = Attachment(url: 'x', mime: 'video/webm', size: 0);
      expect(a.isImage, false);
      expect(a.isVideo, true);
    });

    test('Height=0 → aspectRatio null (chống divide-by-zero)', () {
      final a = Attachment(
        url: 'x',
        mime: 'image/jpeg',
        size: 0,
        width: 100,
        height: 0,
      );
      expect(a.aspectRatio, isNull);
    });
  });

  group('toJson roundtrip', () {
    test('Bỏ field null khi serialize', () {
      final a = Attachment(url: 'x', mime: 'image/png', size: 1);
      final json = a.toJson();
      expect(json.containsKey('name'), false);
      expect(json.containsKey('width'), false);
      expect(json.containsKey('height'), false);
      expect(json.containsKey('durationMs'), false);
    });
  });
}
