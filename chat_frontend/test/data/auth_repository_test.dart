import 'dart:async';

import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/auth_repository.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/data/outbox/outbox_store.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/local_cache_service.dart';
import 'package:chat_frontend/services/notification_service.dart';
import 'package:chat_frontend/services/push_notification_manager.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockApiClient extends Mock implements ApiClient {}

class _MockAuthStorage extends Mock implements AuthStorage {}

class _MockPushNotificationManager extends Mock
    implements PushNotificationManager {}

class _MockLocalCacheService extends Mock implements LocalCacheService {}

class _MockOutboxStorage extends Mock implements OutboxStorage {}

class _MockNotificationService extends Mock implements NotificationService {}

void main() {
  late _MockApiClient api;
  late _MockAuthStorage storage;
  late _MockNotificationService notificationService;
  late _MockLocalCacheService localCache;
  late _MockOutboxStorage outbox;
  late ProviderContainer container;

  setUpAll(() {
    registerFallbackValue(
      const AppUser(id: 'u_fallback', username: 'fb', displayName: 'fb'),
    );
  });

  setUp(() {
    api = _MockApiClient();
    storage = _MockAuthStorage();
    notificationService = _MockNotificationService();
    final pushManager = _MockPushNotificationManager();
    localCache = _MockLocalCacheService();
    outbox = _MockOutboxStorage();

    when(() => storage.readRefreshToken()).thenAnswer((_) async => 'refresh-A');
    when(() => storage.readUserId()).thenAnswer((_) async => 'u_alice');
    when(() => storage.clear()).thenAnswer((_) async {});
    when(() => pushManager.unregisterToken()).thenAnswer((_) async {});
    when(() => pushManager.registerToken()).thenAnswer((_) async {});
    when(() => localCache.clearAll()).thenAnswer((_) async {});
    when(() => localCache.saveMe(any())).thenAnswer((_) async {});
    when(
      () => storage.save(
        token: any(named: 'token'),
        userId: any(named: 'userId'),
        username: any(named: 'username'),
        refreshToken: any(named: 'refreshToken'),
      ),
    ).thenAnswer((_) async {});
    when(() => outbox.deleteAccount(any())).thenAnswer((_) async {});
    when(
      () => notificationService.cancelAllNotifications(),
    ).thenAnswer((_) async {});

    container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        authStorageProvider.overrideWithValue(storage),
        pushNotificationManagerProvider.overrideWithValue(pushManager),
        localCacheServiceProvider.overrideWithValue(localCache),
        outboxStorageProvider.overrideWithValue(outbox),
        notificationServiceProvider.overrideWithValue(notificationService),
      ],
    );
    addTearDown(container.dispose);
  });

  group('AuthRepository.logout', () {
    test(
      'Đăng xuất → gỡ mọi thông báo đang hiện, để nội dung tin nhắn không nằm '
      'lại trên màn khoá',
      () async {
        when(
          () => api.post(
            any(),
            body: any(named: 'body'),
            auth: any(named: 'auth'),
          ),
        ).thenAnswer((_) async => null);

        await container.read(authRepositoryProvider).logout();

        verify(() => notificationService.cancelAllNotifications()).called(1);
      },
    );

    test(
      'Máy chủ từ chối lời gọi đăng xuất (phiên đã bị thu hồi) → vẫn gỡ thông '
      'báo và xoá phiên trên máy',
      () async {
        when(
          () => api.post(
            any(),
            body: any(named: 'body'),
            auth: any(named: 'auth'),
          ),
        ).thenThrow(ApiException(403, sessionRevokedErrorCode, 'đã thu hồi'));

        await container.read(authRepositoryProvider).logout();

        verify(() => notificationService.cancelAllNotifications()).called(1);
        verify(() => storage.clear()).called(1);
      },
    );

    test('Bỏ hàng đợi bị treo (web: tab khác còn giữ database) → vẫn xoá phiên '
        'trên máy, đăng xuất không đứng im', () {
      fakeAsync((async) {
        // given — lệnh xoá hàng đợi không bao giờ xong
        when(
          () => api.post(
            any(),
            body: any(named: 'body'),
            auth: any(named: 'auth'),
          ),
        ).thenAnswer((_) async => null);
        when(
          () => outbox.deleteAccount(any()),
        ).thenAnswer((_) => Completer<void>().future);

        // when
        var finished = false;
        container
            .read(authRepositoryProvider)
            .logout()
            .then((_) => finished = true);
        async.elapse(const Duration(seconds: 5));

        // then
        expect(finished, isTrue, reason: 'logout() phải trả về');
        verify(() => storage.clear()).called(1);
      });
    });
  });

  group('AuthRepository.login', () {
    Map<String, dynamic> loginResponse({required bool mustChangePassword}) => {
      'token': 'jwt-new',
      'expiresIn': 900,
      'refreshToken': 'refresh-new',
      'user': {
        'id': 'u_alice',
        'username': 'alice',
        'displayName': 'Alice',
        'mustChangePassword': mustChangePassword,
      },
    };

    test(
      'Đăng nhập bằng mật khẩu admin cấp → hồ sơ kèm cờ mustChangePassword được '
      'gieo vào cache TRƯỚC khi lưu phiên, để app biết mình bị khoá ngay khung '
      'hình đầu tiên',
      () async {
        // given — mật khẩu vừa được admin đặt lại
        when(
          () => api.post(
            '/api/auth/login',
            body: any(named: 'body'),
            auth: false,
          ),
        ).thenAnswer((_) async => loginResponse(mustChangePassword: true));

        // when
        await container
            .read(authRepositoryProvider)
            .login('alice', 'UUWE-DtqF-4NQ7');

        // then — dọn cache chủ cũ → gieo hồ sơ → rồi mới lưu phiên (lưu phiên
        // làm app dựng lại dịch vụ theo phiên)
        final seeded =
            verifyInOrder([
                  () => localCache.clearAll(),
                  () => localCache.saveMe(captureAny()),
                  () => storage.save(
                    token: 'jwt-new',
                    userId: 'u_alice',
                    username: 'alice',
                    refreshToken: 'refresh-new',
                  ),
                ]).captured[1].single
                as AppUser;
        expect(
          seeded.mustChangePassword,
          isTrue,
          reason: 'cờ khoá phải có sẵn trong cache, không chờ /api/me',
        );
      },
    );

    test('Không ghi được cache hồ sơ → vẫn đăng nhập được (hồ sơ nạp lại từ '
        '/api/me)', () async {
      when(
        () =>
            api.post('/api/auth/login', body: any(named: 'body'), auth: false),
      ).thenAnswer((_) async => loginResponse(mustChangePassword: false));
      when(() => localCache.saveMe(any())).thenThrow(Exception('hive hỏng'));

      final result = await container
          .read(authRepositoryProvider)
          .login('alice', 'secret123');

      expect(result.token, 'jwt-new');
      verify(
        () => storage.save(
          token: 'jwt-new',
          userId: 'u_alice',
          username: 'alice',
          refreshToken: 'refresh-new',
        ),
      ).called(1);
    });
  });
}
