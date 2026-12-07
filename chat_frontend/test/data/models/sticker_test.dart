import 'package:chat_frontend/data/models/sticker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Sticker.fromJson / toJson', () {
    test('Parse đầy đủ field', () {
      final s = Sticker.fromJson({
        'id': 'st_1',
        'url': 'http://cdn/x.png',
        'mime': 'image/png',
        'width': 256,
        'height': 256,
      });
      expect(s.id, 'st_1');
      expect(s.url, 'http://cdn/x.png');
      expect(s.mime, 'image/png');
      expect(s.width, 256);
      expect(s.height, 256);
      expect(s.personal, isFalse, reason: 'thiếu trường → sticker hệ thống');
    });

    test('Feature 039 — personal=true được parse', () {
      final s = Sticker.fromJson({
        'id': 'ps_1',
        'url': 'http://cdn/sticker/personal/a.png',
        'mime': 'image/png',
        'width': 512,
        'height': 384,
        'personal': true,
      });
      expect(s.personal, isTrue);
    });

    test('Roundtrip toJson giữ đủ field', () {
      const s = Sticker(
        id: 'st_2',
        url: 'http://cdn/y.gif',
        mime: 'image/gif',
        width: 200,
        height: 100,
      );
      expect(s.toJson(), {
        'id': 'st_2',
        'url': 'http://cdn/y.gif',
        'mime': 'image/gif',
        'width': 200,
        'height': 100,
        'personal': false,
      });
    });
  });

  // Diện tích = hình vuông cạnh 240, cạnh dài tối đa 300 — xem
  // Sticker.targetSide / maxSide. Đổi giá trị thì cập nhật cả
  // message_bubble_sticker_test.dart; nhóm này từng bị bỏ sót nên đỏ thường
  // trực trên main.
  group('renderSize() — diện tích ≈ vuông 240, cạnh dài ≤ 300, giữ aspect', () {
    test('Square 256×256 → 240×240', () {
      const s = Sticker(
        id: 'x',
        url: 'x',
        mime: 'image/png',
        width: 256,
        height: 256,
      );
      final r = s.renderSize();
      expect(r.width, closeTo(240, 0.01));
      expect(r.height, closeTo(240, 0.01));
    });

    test('Landscape dẹt 100×50 → chạm trần cạnh dài 300×150', () {
      const s = Sticker(
        id: 'x',
        url: 'x',
        mime: 'image/png',
        width: 100,
        height: 50,
      );
      final r = s.renderSize();
      expect(r.width, closeTo(300, 0.01));
      expect(r.height, closeTo(150, 0.01));
    });

    test('Portrait 256×320 → ~215×268, diện tích bằng sticker vuông', () {
      const s = Sticker(
        id: 'x',
        url: 'x',
        mime: 'image/png',
        width: 256,
        height: 320,
      );
      final r = s.renderSize();
      expect(r.width, closeTo(214.7, 0.1));
      expect(r.height, closeTo(268.3, 0.1));
      expect(
        r.width * r.height,
        closeTo(240 * 240, 1),
        reason: 'sticker dáng đứng phải to ngang sticker vuông, không bị hẹp',
      );
    });

    test('Width hoặc height ≤ 0 (sanity) → fallback 240×240', () {
      const s = Sticker(
        id: 'x',
        url: 'x',
        mime: 'image/png',
        width: 0,
        height: 0,
      );
      final r = s.renderSize();
      expect(r.width, 240);
      expect(r.height, 240);
    });
  });
}
