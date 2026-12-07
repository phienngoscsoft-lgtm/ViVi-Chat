import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/services/push_token_registration.dart';

/// Đăng ký token FCM với backend — phần thử lại khi máy vừa cài chưa có token.
///
/// Bối cảnh: `FirebaseMessaging.getToken()` trên máy mới cài hay trả null /
/// ném lỗi vì Play Services chưa đăng ký xong với FCM. Trước đây lần hỏng đó bị
/// nuốt và không thử lại → backend không có token nào của máy → push cuộc gọi
/// bị bỏ và người dùng không đổ chuông cho tới lần mở app sau.
void main() {
  // Không chờ thật trong test: thay hàm sleep bằng bản ghi lại khoảng chờ.
  late List<Duration> waited;
  Future<void> fakeWait(Duration d) async => waited.add(d);

  const testDelays = [Duration(seconds: 3), Duration(seconds: 10)];

  setUp(() => waited = []);

  group('registerDeviceTokenWithRetry', () {
    test(
      'Lấy được token ngay lần đầu → gửi backend một lần, không chờ',
      () async {
        final sentTokens = <String>[];

        final registered = await registerDeviceTokenWithRetry(
          readToken: () async => 'fcm-token-1',
          sendToken: (token) async => sentTokens.add(token),
          retryDelays: testDelays,
          wait: fakeWait,
        );

        expect(registered, isTrue);
        expect(sentTokens, ['fcm-token-1']);
        expect(waited, isEmpty, reason: 'thành công ngay thì không được chờ');
      },
    );

    test(
      'Token null ở lần đầu (máy vừa cài) → thử lại và đăng ký được',
      () async {
        // given — Play Services trả null rồi mới cấp token ở lần thử thứ hai
        final tokensByAttempt = <String?>[null, 'fcm-token-late'];
        var attempt = 0;
        final sentTokens = <String>[];

        // when
        final registered = await registerDeviceTokenWithRetry(
          readToken: () async => tokensByAttempt[attempt++],
          sendToken: (token) async => sentTokens.add(token),
          retryDelays: testDelays,
          wait: fakeWait,
        );

        // then
        expect(registered, isTrue);
        expect(sentTokens, ['fcm-token-late']);
        expect(waited, [testDelays.first]);
      },
    );

    test('getToken ném lỗi (SERVICE_NOT_AVAILABLE) → vẫn thử lại', () async {
      var attempt = 0;
      final sentTokens = <String>[];

      final registered = await registerDeviceTokenWithRetry(
        readToken: () async {
          if (attempt++ == 0) throw StateError('SERVICE_NOT_AVAILABLE');
          return 'fcm-token-2';
        },
        sendToken: (token) async => sentTokens.add(token),
        retryDelays: testDelays,
        wait: fakeWait,
      );

      expect(registered, isTrue);
      expect(sentTokens, ['fcm-token-2']);
    });

    test('Gửi backend lỗi (mất mạng) → thử lại lượt sau', () async {
      var sendAttempt = 0;

      final registered = await registerDeviceTokenWithRetry(
        readToken: () async => 'fcm-token-3',
        sendToken: (_) async {
          if (sendAttempt++ == 0) throw Exception('SocketException');
        },
        retryDelays: testDelays,
        wait: fakeWait,
      );

      expect(registered, isTrue);
      expect(sendAttempt, 2);
    });

    test('Hỏng suốt → bỏ cuộc sau đúng số lần cho phép, trả false', () async {
      var attempts = 0;

      final registered = await registerDeviceTokenWithRetry(
        readToken: () async {
          attempts++;
          return null;
        },
        sendToken: (_) async => fail('không được gửi khi chưa có token'),
        retryDelays: testDelays,
        wait: fakeWait,
      );

      expect(registered, isFalse);
      expect(attempts, testDelays.length + 1, reason: 'lần đầu + mỗi lần chờ');
      expect(waited, testDelays);
    });

    test(
      'Đăng xuất giữa chừng (isStale) → dừng, không gắn token vào tài khoản cũ',
      () async {
        var stale = false;
        var attempts = 0;
        final sentTokens = <String>[];

        final registered = await registerDeviceTokenWithRetry(
          readToken: () async {
            attempts++;
            stale = true; // người dùng đăng xuất ngay sau lần thử đầu
            return null;
          },
          sendToken: (token) async => sentTokens.add(token),
          isStale: () => stale,
          retryDelays: testDelays,
          wait: fakeWait,
        );

        expect(registered, isFalse);
        expect(attempts, 1, reason: 'lượt đã cũ thì không thử tiếp');
        expect(sentTokens, isEmpty);
      },
    );
  });
}
