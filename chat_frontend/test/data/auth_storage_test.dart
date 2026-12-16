import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// In-memory backend cho `FlutterSecureStorage` qua MethodChannel mock.
/// Cho phép test save → read → clear mà không cần platform thật.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  final values = <String, String>{};

  setUp(() {
    values.clear();
    sessionPersistenceFailure.value = null; // notifier toàn cục — tránh rò rỉ
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          final args = (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
          switch (call.method) {
            case 'read':
              return values[args['key'] as String];
            case 'write':
              values[args['key'] as String] = args['value'] as String;
              return null;
            case 'delete':
              values.remove(args['key'] as String);
              return null;
            case 'readAll':
              return Map<String, String>.from(values);
            case 'deleteAll':
              values.clear();
              return null;
            case 'containsKey':
              return values.containsKey(args['key'] as String);
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('save → read* trả đúng giá trị đã lưu', () async {
    final auth = AuthStorage();
    await auth.save(
      token: 'tok-abc',
      userId: 'u_1',
      username: 'alice',
      refreshToken: 'ref-xyz',
    );

    expect(await auth.readToken(), 'tok-abc');
    expect(await auth.readUserId(), 'u_1');
    expect(await auth.readUsername(), 'alice');
    expect(await auth.readRefreshToken(), 'ref-xyz');
  });

  test(
    'clear() xoá toàn bộ field token/userId/username/refreshToken',
    () async {
      final auth = AuthStorage();
      await auth.save(
        token: 'tok-abc',
        userId: 'u_1',
        username: 'alice',
        refreshToken: 'ref-xyz',
      );

      await auth.clear();

      expect(await auth.readToken(), isNull);
      expect(await auth.readUserId(), isNull);
      expect(await auth.readUsername(), isNull);
      expect(await auth.readRefreshToken(), isNull);
    },
  );

  test(
    'save ghi refresh token TRƯỚC access token (app bị tắt giữa chừng vẫn còn refresh token mới)',
    () async {
      final writtenKeys = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'write') {
              final args = (call.arguments as Map).cast<String, dynamic>();
              writtenKeys.add(args['key'] as String);
            }
            return null;
          });

      await AuthStorage().save(
        token: 'tok-abc',
        userId: 'u_1',
        username: 'alice',
        refreshToken: 'ref-xyz',
      );

      expect(
        writtenKeys.indexOf('app_refresh_token'),
        lessThan(writtenKeys.indexOf('app_jwt')),
      );
    },
  );

  test('save và clear đều bump auth notifier (router refresh hook)', () async {
    final notifier = ValueNotifier<int>(0);
    final auth = AuthStorage(notifier: notifier);

    final v0 = notifier.value;
    await auth.save(token: 't', userId: 'u', username: 'alice');
    expect(
      notifier.value,
      greaterThan(v0),
      reason: 'save phải bump notifier để router re-evaluate redirect',
    );

    final v1 = notifier.value;
    await auth.clear();
    expect(
      notifier.value,
      greaterThan(v1),
      reason: 'clear phải bump notifier để router đẩy về /login',
    );
  });

  test('read khi chưa save → trả null', () async {
    final auth = AuthStorage();
    expect(await auth.readToken(), isNull);
  });

  group('Dữ liệu hỏng trên máy người dùng — chuỗi rỗng', () {
    test(
      'giá trị rỗng trong secure storage → mọi read* trả null (không có trạng thái "nửa đăng nhập")',
      () async {
        // given — máy đã dính chuỗi rỗng do bản cũ ghi đè khi xoá thất bại
        values.addAll({
          'app_jwt': '',
          'user_id': '',
          'username': '',
          'app_refresh_token': '',
        });

        final auth = AuthStorage();

        // then — userId rỗng KHÔNG được coi là đã đăng nhập, nếu không
        // `myUserIdProvider` sẽ chạy nhánh có phiên trong khi router đá về /login
        expect(await auth.readToken(), isNull);
        expect(
          await auth.readUserId(),
          isNull,
          reason:
              'user_id rỗng phải là "chưa đăng nhập", đồng bộ với readToken',
        );
        expect(await auth.readUsername(), isNull);
        expect(await auth.readRefreshToken(), isNull);
      },
    );

    test('delete lỗi → ghi đè rỗng để phiên cũ không dùng lại được', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            final args =
                (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
            switch (call.method) {
              case 'read':
                return values[args['key'] as String];
              case 'write':
                values[args['key'] as String] = args['value'] as String;
                return null;
              case 'delete':
                throw PlatformException(code: 'WRITE_ERROR');
            }
            return null;
          });

      final auth = AuthStorage();
      await auth.save(token: 'tok-abc', userId: 'u_1', username: 'alice');

      await auth.clear();

      // macOS trả -25244 cho delete nhưng vẫn cho write. Giữ nguyên token cũ ở
      // đây nghĩa là "Đăng xuất" không đăng xuất được: lần mở app sau đọc lại
      // token và vào thẳng.
      expect(values['app_jwt'], '');
      expect(values['user_id'], '');

      // Và phải đọc ra `null`, nếu không lại rơi vào trạng thái "nửa đăng nhập"
      // — router coi là chưa đăng nhập còn myUserIdProvider coi là đã đăng nhập.
      final reopened = AuthStorage();
      expect(await reopened.readToken(), isNull);
      expect(await reopened.readUserId(), isNull);
    });

    test('read lỗi KHÔNG được xoá phiên đăng nhập trên đĩa', () async {
      values.addAll({'app_jwt': 'tok-abc', 'user_id': 'u_1'});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'read') {
              throw PlatformException(code: 'READ_ERROR');
            }
            if (call.method == 'deleteAll') {
              values.clear();
            }
            return null;
          });

      final auth = AuthStorage();
      expect(await auth.readToken(), isNull);

      // Lỗi đọc có thể chỉ là tạm thời (antivirus, DPAPI trục trặc một lần) —
      // xoá sạch ở đây là đăng xuất người dùng vì một sự cố có thể tự khỏi.
      expect(
        values['app_jwt'],
        'tok-abc',
        reason: 'dữ liệu phải còn nguyên để lần khởi động sau đọc lại được',
      );
    });
  });

  group('Cảnh báo khi không lưu được phiên xuống máy', () {
    test('ghi token thất bại → phát cảnh báo kèm mã lỗi nền tảng', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'write') {
              throw PlatformException(
                code: '-25244',
                message: 'Invalid attempt to change the owner of this item.',
              );
            }
            return null;
          });

      final auth = AuthStorage();
      await auth.save(token: 'tok-abc', userId: 'u_1', username: 'alice');

      final failure = sessionPersistenceFailure.value;
      expect(
        failure,
        isNotNull,
        reason:
            'không báo thì người dùng chỉ thấy app "tự đăng xuất" ở lần mở sau',
      );
      // Mã lỗi là thứ duy nhất tra được nguyên nhân (ở đây: Keychain/Credential
      // Manager từ chối ghi) — phải tới được tay người dùng, không chỉ nằm ở log.
      expect(failure!.code, '-25244');
      expect(failure.message, contains('change the owner'));
    });

    test(
      'ghi refresh token thất bại dù access token ghi được → vẫn phát cảnh báo',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              final args = (call.arguments as Map).cast<String, dynamic>();
              if (call.method == 'write' &&
                  args['key'] == 'app_refresh_token') {
                throw PlatformException(code: '-34018', message: 'no keychain');
              }
              return null;
            });

        final auth = AuthStorage();
        await auth.save(
          token: 'tok-abc',
          userId: 'u_1',
          username: 'alice',
          refreshToken: 'ref-xyz',
        );

        expect(
          sessionPersistenceFailure.value?.code,
          '-34018',
          reason:
              'mất refresh token thì phiên chết khi access token hết hạn — '
              'im lặng là người dùng bị đăng xuất mà không rõ vì sao',
        );
      },
    );

    test('ghi token thành công → gỡ cảnh báo cũ', () async {
      sessionPersistenceFailure.value = const SessionPersistenceFailure(
        code: '-25244',
        message: 'lần đăng nhập trước thất bại',
      );

      final auth = AuthStorage();
      await auth.save(token: 'tok-abc', userId: 'u_1', username: 'alice');

      expect(sessionPersistenceFailure.value, isNull);
    });
  });

  test(
    'clear() vẫn dọn dẹp in-memory cache và bump notifier ngay cả khi secure storage delete bị lỗi (-25244)',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'delete') {
              throw PlatformException(
                code: '-25244',
                message: 'Invalid attempt to change the owner of this item.',
              );
            }
            return null;
          });

      final notifier = ValueNotifier<int>(0);
      final auth = AuthStorage(notifier: notifier);
      await auth.save(token: 'tok-abc', userId: 'u_1', username: 'alice');

      final v0 = notifier.value;
      await auth.clear();

      expect(await auth.readToken(), isNull);
      expect(await auth.readUserId(), isNull);
      expect(notifier.value, greaterThan(v0));
    },
  );
}
