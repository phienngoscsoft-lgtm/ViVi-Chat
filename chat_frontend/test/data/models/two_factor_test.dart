import 'package:chat_frontend/core/errors/user_facing_error.dart';
import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/models/two_factor.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature 043 — xác thực 2 lớp.
void main() {
  group('TwoFactorStatus.fromJson', () {
    test('Đọc đủ trường', () {
      final status = TwoFactorStatus.fromJson({
        'enabled': true,
        'recoveryCodesRemaining': 7,
        'setupRequired': false,
      });

      expect(status.enabled, isTrue);
      expect(status.recoveryCodesRemaining, 7);
      expect(status.setupRequired, isFalse);
    });

    test('Thiếu trường → tắt, không bắt buộc (không chặn nhầm app)', () {
      final status = TwoFactorStatus.fromJson({});

      expect(status.enabled, isFalse);
      expect(status.setupRequired, isFalse);
    });
  });

  group('friendlyErrorMessage — mã lỗi 2FA', () {
    test(
      '401 INVALID_TWO_FACTOR_CODE → báo sai mã, không phải "phiên hết hạn"',
      () {
        final message = friendlyErrorMessage(
          ApiException(401, invalidTwoFactorCodeErrorCode, 'x'),
        );

        expect(message, contains('Mã xác thực'));
      },
    );

    test('401 TWO_FACTOR_CHALLENGE_EXPIRED → nhắc đăng nhập lại', () {
      final message = friendlyErrorMessage(
        ApiException(401, twoFactorChallengeExpiredErrorCode, 'x'),
      );

      expect(message, contains('đăng nhập lại'));
    });
  });
}
