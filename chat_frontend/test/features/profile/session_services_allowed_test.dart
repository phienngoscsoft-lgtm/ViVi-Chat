import 'dart:async';

import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/features/profile/profile_state.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Hồ sơ giả: trả [user] ngay, hoặc treo mãi khi [user] là null (đang nạp).
class _FakeMeNotifier extends MeNotifier {
  _FakeMeNotifier(this._user, {required this.onBuild});

  final AppUser? _user;
  final void Function() onBuild;

  @override
  FutureOr<AppUser> build() {
    onBuild();
    return _user ?? Completer<AppUser>().future;
  }
}

AppUser _alice({required bool mustChangePassword}) => AppUser(
  id: 'u_alice',
  username: 'alice',
  displayName: 'Alice',
  mustChangePassword: mustChangePassword,
);

void main() {
  late int meBuilds;

  setUp(() => meBuilds = 0);

  ProviderContainer containerFor({
    required String? signedInUserId,
    required AppUser? me,
  }) {
    final container = ProviderContainer(
      overrides: [
        myUserIdProvider.overrideWith((ref) async => signedInUserId),
        meProvider.overrideWith(
          () => _FakeMeNotifier(me, onBuild: () => meBuilds++),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// Giữ provider sống và chờ `myUserIdProvider` trả giá trị.
  Future<bool> settledValue(ProviderContainer container) async {
    container.listen(sessionServicesAllowedProvider, (_, _) {});
    await container.read(myUserIdProvider.future);
    return container.read(sessionServicesAllowedProvider);
  }

  group('sessionServicesAllowedProvider', () {
    test('Chưa đăng nhập → không chạy dịch vụ, và không gọi /api/me', () async {
      final container = containerFor(signedInUserId: null, me: null);

      expect(await settledValue(container), isFalse);
      expect(
        meBuilds,
        0,
        reason: 'hỏi cờ khoá là dựng meProvider — tức gọi /api/me không token',
      );
    });

    test('Đăng nhập bình thường → chạy dịch vụ theo phiên', () async {
      final container = containerFor(
        signedInUserId: 'u_alice',
        me: _alice(mustChangePassword: false),
      );

      expect(await settledValue(container), isTrue);
    });

    test(
      'Mật khẩu do admin cấp → KHÔNG chạy dịch vụ (backend chặn mọi API bằng '
      '403, lỗi nhận lúc đó sẽ nằm lại sau khi đổi xong)',
      () async {
        final container = containerFor(
          signedInUserId: 'u_alice',
          me: _alice(mustChangePassword: true),
        );

        expect(await settledValue(container), isFalse);
      },
    );

    test(
      'Hồ sơ chưa nạp xong → vẫn chạy dịch vụ, không nhốt người dùng offline',
      () async {
        final container = containerFor(signedInUserId: 'u_alice', me: null);

        expect(await settledValue(container), isTrue);
      },
    );
  });
}
