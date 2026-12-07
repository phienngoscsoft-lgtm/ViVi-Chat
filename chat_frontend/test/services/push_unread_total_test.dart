// Android không có `aps.badge`: các con số chưa đọc lúc app đã tắt lấy từ data
// payload của push (backend: PushNotificationService.send) — `badge` là tổng,
// `conversationUnread` là của riêng hội thoại mà push nói tới.

import 'package:chat_frontend/services/push_notification_manager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('notificationBodyFromPush — nội dung thông báo màn hình khoá', () {
    test(
      'Push data-only có `:v` → 😃 (thông báo hệ điều hành chỉ chữ thuần)',
      () {
        expect(
          notificationBodyFromPush(
            notificationBody: null,
            data: {'type': 'message', 'body': 'haha :v'},
          ),
          'haha 😃',
        );
      },
    );

    test('Khối notification có sẵn → ưu tiên nó, vẫn đổi `:v`', () {
      expect(
        notificationBodyFromPush(
          notificationBody: 'An: :v',
          data: {'body': 'khác'},
        ),
        'An: 😃',
      );
    });

    test('`abc:v` dính liền chữ → giữ nguyên', () {
      expect(
        notificationBodyFromPush(
          notificationBody: null,
          data: {'body': 'abc:v'},
        ),
        'abc:v',
      );
    });

    test('Push không có nội dung → chuỗi rỗng (không vẽ thông báo)', () {
      expect(notificationBodyFromPush(notificationBody: null, data: {}), '');
    });
  });

  group('unreadTotalFromPushData', () {
    test('Push tin nhắn mang badge "7" → 7', () {
      expect(unreadTotalFromPushData({'type': 'message', 'badge': '7'}), 7);
    });

    test('Push "đã đọc ở máy khác" mang badge "0" → 0 (gỡ số)', () {
      expect(unreadTotalFromPushData({'type': 'read', 'badge': '0'}), 0);
    });

    test('Push không có badge (vd báo có bản cập nhật) → null, giữ số cũ', () {
      expect(unreadTotalFromPushData({'type': 'app_update'}), isNull);
    });

    test('badge không phải số → null, không đặt bừa', () {
      expect(unreadTotalFromPushData({'badge': 'abc'}), isNull);
    });

    test('badge âm → null', () {
      expect(unreadTotalFromPushData({'badge': '-1'}), isNull);
    });
  });

  // Launcher không cho app tự đặt số (Xiaomi, Samsung ở chế độ số…) cộng số trên
  // từng thông báo để ra số trên icon.
  group(
    'notificationNumberFromPushData — số gắn vào thông báo của hội thoại',
    () {
      test('Push tin nhắn, hội thoại còn 5 tin chưa đọc → 5', () {
        expect(
          notificationNumberFromPushData({
            'type': 'message',
            'conversationUnread': '5',
          }),
          5,
        );
      });

      test(
        'Push tin nhắn không mang số (máy chủ cũ, hoặc hội thoại đang tắt thông báo) → null, thông báo tự tính là 1',
        () {
          expect(notificationNumberFromPushData({'type': 'message'}), isNull);
        },
      );

      test('Số bằng 0 → null, không gắn số 0 vào thông báo', () {
        expect(
          notificationNumberFromPushData({
            'type': 'message',
            'conversationUnread': '0',
          }),
          isNull,
        );
      });

      test(
        'Push nhắc hẹn dù có số của hội thoại → null: nhắc hẹn không phải tin '
        'chưa đọc',
        () {
          expect(
            notificationNumberFromPushData({
              'type': 'appointment',
              'conversationUnread': '5',
            }),
            isNull,
          );
        },
      );

      test('Số không hợp lệ → null', () {
        expect(
          notificationNumberFromPushData({
            'type': 'message',
            'conversationUnread': 'abc',
          }),
          isNull,
        );
      });
    },
  );
}
