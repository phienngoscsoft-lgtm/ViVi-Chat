import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/models/avatar.dart';

/// Avatar.singleUrl — dựng Avatar từ một URL đơn (vd metadata participant trong
/// cuộc gọi chỉ mang một URL) để tái dùng các widget nhận [Avatar].
void main() {
  group('Avatar.singleUrl', () {
    test('mọi size trỏ cùng một URL', () {
      const url = 'http://cdn.test/avatars/user/k/large.png';

      final avatar = Avatar.singleUrl(url);

      expect(avatar.smallUrl, url);
      expect(avatar.mediumUrl, url);
      expect(avatar.largeUrl, url);
      expect(avatar.xlargeUrl, url);
    });

    test('urlForSize trả cùng URL bất kể kích thước render', () {
      const url = 'http://cdn.test/avatars/user/k/large.png';

      final avatar = Avatar.singleUrl(url);

      expect(avatar.urlForSize(48), url);
      expect(avatar.urlForSize(96), url);
      expect(avatar.urlForSize(256), url);
    });
  });
}
