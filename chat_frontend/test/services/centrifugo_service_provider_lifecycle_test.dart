import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

/// Vòng đời của [centrifugoServiceProvider] theo tài khoản đăng nhập.
///
/// Khung chat, cấu hình nhóm, bảng tin lấy service bằng `read` một lần rồi giữ
/// stream subscribe suốt vòng đời của chúng. Service bị dựng lại ngoài ý muốn thì
/// các stream đó treo trên service đã dispose: khung chat đang mở ngừng nhận tin
/// trong khi danh sách hội thoại (watch provider nên subscribe lại) vẫn cập nhật.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({
      'user_id': 'u_alice',
      'username': 'alice',
      'app_jwt': 'expired-access-token',
      'app_refresh_token': 'refresh-token-1',
    });
    container = ProviderContainer();
    // Giữ service sống giống globalMessageListenerProvider đang watch nó.
    container.listen(centrifugoServiceProvider, (_, _) {});
    await container.read(myUserIdProvider.future);
  });

  tearDown(() => container.dispose());

  Future<void> settleAuthChange() async {
    await container.read(myUserIdProvider.future);
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  group('centrifugoServiceProvider', () {
    test(
      'Làm mới access token của cùng tài khoản → giữ nguyên service',
      () async {
        final serviceBeforeRefresh = container.read(centrifugoServiceProvider);

        // Đúng lời gọi ApiClient._tryRefreshToken thực hiện sau khi gặp 401.
        await container
            .read(authStorageProvider)
            .save(
              token: 'new-access-token',
              userId: 'u_alice',
              username: 'alice',
              refreshToken: 'refresh-token-2',
            );
        await settleAuthChange();

        expect(
          container.read(centrifugoServiceProvider),
          same(serviceBeforeRefresh),
          reason:
              'dựng lại service làm stream của màn đang mở treo trên service '
              'đã dispose',
        );
      },
    );

    test('Đăng xuất → dựng service mới', () async {
      final serviceOfAlice = container.read(centrifugoServiceProvider);

      await container.read(authStorageProvider).clear();
      await settleAuthChange();

      expect(
        container.read(centrifugoServiceProvider),
        isNot(same(serviceOfAlice)),
        reason: 'kênh của người vừa đăng xuất không được sống sang phiên sau',
      );
    });

    test('Đăng nhập tài khoản khác → dựng service mới', () async {
      final serviceOfAlice = container.read(centrifugoServiceProvider);

      await container
          .read(authStorageProvider)
          .save(
            token: 'bob-access-token',
            userId: 'u_bob',
            username: 'bob',
            refreshToken: 'bob-refresh-token',
          );
      await settleAuthChange();

      expect(
        container.read(centrifugoServiceProvider),
        isNot(same(serviceOfAlice)),
        reason: 'tài khoản mới phải có kết nối và kênh subscribe của riêng nó',
      );
    });
  });
}
