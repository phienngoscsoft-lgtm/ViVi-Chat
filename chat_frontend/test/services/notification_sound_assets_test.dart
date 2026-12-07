import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/services/notification_channels.dart';

/// Chuông tin nhắn tồn tại ở BA nơi độc lập (asset Flutter cho chuông in-app,
/// `res/raw` cho notification Android, tên file trong APNs payload cho iOS) và
/// không nơi nào tự kiểm tra được nơi kia lúc biên dịch. Nhóm test này là chốt
/// duy nhất bắt lệch — đổi chuông mà quên một nơi là "máy thật không ăn".
void main() {
  const soundFileName = 'message_notification.wav';
  final assetSound = File('assets/sounds/$soundFileName');
  final androidRawSound = File('android/app/src/main/res/raw/$soundFileName');

  group('Chuông tin nhắn — đồng bộ giữa các nền tảng', () {
    test('Chuông Android nằm trong res/raw và trùng byte với asset Flutter '
        '(hệ điều hành không đọc được file trong flutter_assets)', () {
      expect(
        androidRawSound.existsSync(),
        isTrue,
        reason: 'Thiếu ${androidRawSound.path} → Android phát chuông mặc định',
      );
      expect(
        androidRawSound.readAsBytesSync(),
        equals(assetSound.readAsBytesSync()),
        reason: 'res/raw lệch so với asset → in-app và thông báo khác tiếng',
      );
    });

    test('Tên raw resource Android khớp file thật, không kèm đuôi mở rộng', () {
      expect('$androidMessageSoundResource.wav', soundFileName);
    });

    test('Tên file chuông iOS khớp asset được chép sang Library/Sounds', () {
      expect(iosMessageSoundFileName, soundFileName);
    });

    test(
      'default_notification_channel_id trong AndroidManifest trùng '
      'messagesNotificationChannelId (lệch → FCM vẽ vào kênh không tồn tại)',
      () {
        final manifest = File(
          'android/app/src/main/AndroidManifest.xml',
        ).readAsStringSync();

        expect(
          manifest,
          contains('android:value="$messagesNotificationChannelId"'),
        );
        for (final legacyChannelId in legacyMessagesNotificationChannelIds) {
          expect(
            manifest,
            isNot(contains('android:value="$legacyChannelId"')),
            reason: 'Manifest còn trỏ tới kênh đời cũ $legacyChannelId',
          );
        }
      },
    );

    test('Kênh hiện tại không nằm trong danh sách kênh đời cũ '
        '(quên bump id khi đổi chuông = Android giữ chuông cũ vĩnh viễn)', () {
      expect(
        legacyMessagesNotificationChannelIds,
        isNot(contains(messagesNotificationChannelId)),
      );
    });
  });
}
