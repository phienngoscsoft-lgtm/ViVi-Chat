import 'package:chat_frontend/data/models/profile_cover.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:flutter_test/flutter_test.dart';

const _cover = ProfileCover(
  regularUrl: 'https://cdn.example.com/avatars/cover/k/720.jpg',
  largeUrl: 'https://cdn.example.com/avatars/cover/k/1500.jpg',
);

void main() {
  group('ProfileCover.urlForWidth — chọn cỡ theo chiều rộng vẽ thật', () {
    test('Vẽ rộng ≤ 720px thật (popup 360px × màn 2x) → dùng bản 720', () {
      expect(_cover.urlForWidth(720), _cover.regularUrl);
    });

    test('Vẽ rộng hơn 720px thật (popup 400px × màn 2x) → dùng bản 1500', () {
      expect(_cover.urlForWidth(800), _cover.largeUrl);
    });
  });

  group('AppUser.fromJson — trường cover từ API hồ sơ', () {
    test('Hồ sơ có ảnh bìa → đọc đủ 2 URL', () {
      final user = AppUser.fromJson({
        'id': 'u_1',
        'username': 'hue',
        'displayName': 'Huệ',
        'cover': _cover.toJson(),
      });

      expect(user.cover?.regularUrl, _cover.regularUrl);
      expect(user.cover?.largeUrl, _cover.largeUrl);
    });

    test('Hồ sơ chưa đặt ảnh bìa (thiếu trường cover) → cover = null', () {
      final user = AppUser.fromJson({
        'id': 'u_1',
        'username': 'hue',
        'displayName': 'Huệ',
      });

      expect(user.cover, isNull);
    });

    test(
      'copyWith(clearCover: true) → bỏ ảnh bìa, giữ nguyên các trường khác',
      () {
        const user = AppUser(
          id: 'u_1',
          username: 'hue',
          displayName: 'Huệ',
          cover: _cover,
        );

        final cleared = user.copyWith(clearCover: true);

        expect(cleared.cover, isNull);
        expect(cleared.displayName, 'Huệ');
      },
    );
  });
}
