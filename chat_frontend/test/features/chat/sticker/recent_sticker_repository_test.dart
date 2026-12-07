import 'package:chat_frontend/features/chat/sticker/state/recent_sticker_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  group('RecentStickerRepository.load', () {
    test('User chưa có dữ liệu → list rỗng', () async {
      final repo = RecentStickerRepository();

      final list = await repo.load('u_alice');

      expect(list, isEmpty);
    });

    test('User khác → key riêng, không leak cross-user', () async {
      SharedPreferences.setMockInitialValues({
        'sticker_recent_u_alice': '["st_1","st_2"]',
      });
      final repo = RecentStickerRepository();

      final alice = await repo.load('u_alice');
      final bob = await repo.load('u_bob');

      expect(alice, ['st_1', 'st_2']);
      expect(bob, isEmpty);
    });
  });

  group('RecentStickerRepository.recordSend', () {
    test('Prepend id mới vào đầu list', () async {
      final repo = RecentStickerRepository();
      await repo.recordSend('u_alice', 'st_1');

      final list = await repo.recordSend('u_alice', 'st_2');

      expect(list, ['st_2', 'st_1']);
    });

    test('Dedupe: gửi lại id đã có → di chuyển lên đầu', () async {
      final repo = RecentStickerRepository();
      await repo.recordSend('u_alice', 'st_1');
      await repo.recordSend('u_alice', 'st_2');
      await repo.recordSend('u_alice', 'st_3');

      final list = await repo.recordSend('u_alice', 'st_1');

      expect(list, ['st_1', 'st_3', 'st_2']);
    });

    test('Vượt 20 entry → trim đuôi (FIFO giữ 20 cái mới nhất)', () async {
      final repo = RecentStickerRepository();
      for (int i = 0; i < 25; i++) {
        await repo.recordSend('u_alice', 'st_$i');
      }

      final list = await repo.load('u_alice');

      expect(list.length, 20);
      expect(list.first, 'st_24'); // mới nhất ở đầu
      expect(list.last, 'st_5'); // st_0..st_4 đã bị đẩy ra
    });
  });

  group('RecentStickerRepository.filterAlive', () {
    test(
      'Loại bỏ entry không có trong aliveIds, persist nếu có thay đổi',
      () async {
        SharedPreferences.setMockInitialValues({
          'sticker_recent_u_alice': '["st_1","st_2","st_3"]',
        });
        final repo = RecentStickerRepository();

        final filtered = await repo.filterAlive('u_alice', {'st_1', 'st_3'});

        expect(filtered, ['st_1', 'st_3']);

        // Reload từ prefs phải thấy list đã persist mới
        final reloaded = await repo.load('u_alice');
        expect(reloaded, ['st_1', 'st_3']);
      },
    );

    test('Không có entry nào bị loại → giữ nguyên', () async {
      SharedPreferences.setMockInitialValues({
        'sticker_recent_u_alice': '["st_1","st_2"]',
      });
      final repo = RecentStickerRepository();

      final filtered = await repo.filterAlive('u_alice', {'st_1', 'st_2'});

      expect(filtered, ['st_1', 'st_2']);
    });
  });
}
