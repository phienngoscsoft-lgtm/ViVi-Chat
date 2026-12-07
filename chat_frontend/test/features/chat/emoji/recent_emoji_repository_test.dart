import 'package:chat_frontend/features/chat/emoji/recent_emoji_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  group('RecentEmojiRepository.load', () {
    test('User chưa dùng emoji nào → list rỗng', () async {
      final repository = RecentEmojiRepository();

      final recent = await repository.load('u_alice');

      expect(recent, isEmpty);
    });

    test('Hai user cùng máy → key riêng, không lẫn dữ liệu', () async {
      SharedPreferences.setMockInitialValues({
        'emoji_recent_u_alice': '["😀","😂"]',
      });
      final repository = RecentEmojiRepository();

      final alice = await repository.load('u_alice');
      final bob = await repository.load('u_bob');

      expect(alice, ['😀', '😂']);
      expect(bob, isEmpty);
    });

    test('Dữ liệu lưu hỏng (không phải list JSON) → list rỗng', () async {
      SharedPreferences.setMockInitialValues({
        'emoji_recent_u_alice': 'không-phải-json',
      });
      final repository = RecentEmojiRepository();

      expect(await repository.load('u_alice'), isEmpty);
    });
  });

  group('RecentEmojiRepository.recordUse', () {
    test('Emoji mới chọn được đưa lên đầu danh sách', () async {
      final repository = RecentEmojiRepository();
      await repository.recordUse('u_alice', '😀');

      final recent = await repository.recordUse('u_alice', '😂');

      expect(recent, ['😂', '😀']);
    });

    test('Chọn lại emoji đã có → nhảy lên đầu, không nhân đôi', () async {
      final repository = RecentEmojiRepository();
      await repository.recordUse('u_alice', '😀');
      await repository.recordUse('u_alice', '😂');
      await repository.recordUse('u_alice', '❤️');

      final recent = await repository.recordUse('u_alice', '😀');

      expect(recent, ['😀', '❤️', '😂']);
    });

    test('Vượt 21 emoji → cắt đuôi, giữ 21 cái mới nhất', () async {
      final repository = RecentEmojiRepository();
      // 26 emoji khác nhau: 🙀 và 25 ký tự kế tiếp trong bảng mã.
      final emojis = [
        for (int i = 0; i < 26; i++) String.fromCharCode(0x1F600 + i),
      ];
      for (final emoji in emojis) {
        await repository.recordUse('u_alice', emoji);
      }

      final recent = await repository.load('u_alice');

      expect(recent.length, 21);
      expect(recent.first, emojis.last, reason: 'mới nhất phải nằm đầu');
      expect(recent.last, emojis[26 - 21]);
    });

    test('Ghi rồi đọc lại từ storage → dữ liệu đã persist', () async {
      final repository = RecentEmojiRepository();
      await repository.recordUse('u_alice', '🎉');

      expect(await RecentEmojiRepository().load('u_alice'), ['🎉']);
    });
  });
}
