import 'package:chat_frontend/data/models/user.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature 041 — nguồn xác thực của tài khoản quyết định có hiện thao tác mật khẩu hay không.
void main() {
  Map<String, dynamic> userJson({Object? authSource}) => {
    'id': 'u_1',
    'username': 'alice',
    'displayName': 'Alice',
    'authSource': ?authSource,
  };

  group('AppUser.authSource', () {
    test('"LDAP" → tài khoản LDAP', () {
      final user = AppUser.fromJson(userJson(authSource: 'LDAP'));

      expect(user.authSource, AuthSource.ldap);
      expect(user.isLdapAccount, isTrue);
    });

    test('"LOCAL" → tài khoản nội bộ', () {
      final user = AppUser.fromJson(userJson(authSource: 'LOCAL'));

      expect(user.isLdapAccount, isFalse);
    });

    test(
      'Thiếu trường (máy chủ cũ) → coi là nội bộ, vẫn hiện đổi mật khẩu',
      () {
        final user = AppUser.fromJson(userJson());

        expect(user.authSource, AuthSource.local);
      },
    );

    test(
      'toJson → fromJson giữ nguyên nguồn, copyWith không làm mất nguồn',
      () {
        final user = AppUser.fromJson(userJson(authSource: 'LDAP'));

        expect(AppUser.fromJson(user.toJson()).isLdapAccount, isTrue);
        expect(user.copyWith(displayName: 'Alice 2').isLdapAccount, isTrue);
      },
    );
  });
}
