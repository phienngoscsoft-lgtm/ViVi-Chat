/// Trạng thái xác thực 2 lớp của tài khoản hiện tại (feature 043).
class TwoFactorStatus {
  const TwoFactorStatus({
    required this.enabled,
    required this.recoveryCodesRemaining,
    required this.setupRequired,
  });

  final bool enabled;
  final int recoveryCodesRemaining;

  /// Công ty bắt buộc 2FA mà người này chưa bật — app phải đưa vào màn thiết lập.
  final bool setupRequired;

  factory TwoFactorStatus.fromJson(Map<String, dynamic> json) =>
      TwoFactorStatus(
        enabled: json['enabled'] as bool? ?? false,
        recoveryCodesRemaining:
            (json['recoveryCodesRemaining'] as num?)?.toInt() ?? 0,
        setupRequired: json['setupRequired'] as bool? ?? false,
      );
}

/// Bước 1 thiết lập: [otpauthUri] để vẽ QR, [secret] để gõ tay khi không quét được.
class TwoFactorSetup {
  const TwoFactorSetup({required this.secret, required this.otpauthUri});

  final String secret;
  final String otpauthUri;

  factory TwoFactorSetup.fromJson(Map<String, dynamic> json) => TwoFactorSetup(
    secret: json['secret'] as String,
    otpauthUri: json['otpauthUri'] as String,
  );
}
