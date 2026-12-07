import 'package:chat_frontend/core/errors/user_facing_error.dart';
import 'package:chat_frontend/data/api_client.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature 041 — mã lỗi đăng nhập LDAP được ưu tiên hơn status HTTP.
void main() {
  group('friendlyErrorMessage — mã lỗi LDAP', () {
    test(
      '503 LDAP_UNAVAILABLE → nói rõ là máy chủ xác thực của công ty, không phải lỗi máy chủ chung',
      () {
        final message = friendlyErrorMessage(
          ApiException(503, ldapUnavailableErrorCode, 'whatever'),
        );

        expect(message, contains('máy chủ xác thực của công ty'));
      },
    );

    test('403 LDAP_ACCESS_DENIED → báo chưa được cấp quyền dùng ứng dụng', () {
      final message = friendlyErrorMessage(
        ApiException(403, ldapAccessDeniedErrorCode, 'x'),
      );

      expect(message, contains('chưa được cấp quyền'));
    });

    test(
      '400 PASSWORD_MANAGED_BY_LDAP → hướng dẫn đổi mật khẩu ở hệ thống công ty',
      () {
        final message = friendlyErrorMessage(
          ApiException(400, passwordManagedByLdapErrorCode, 'x'),
        );

        expect(message, contains('hệ thống của công ty'));
      },
    );

    test('503 không mang mã LDAP → vẫn là câu lỗi máy chủ chung như cũ', () {
      final message = friendlyErrorMessage(
        ApiException(503, 'SERVICE_UNAVAILABLE', 'x'),
      );

      expect(message, isNot(contains('xác thực của công ty')));
    });
  });
}
