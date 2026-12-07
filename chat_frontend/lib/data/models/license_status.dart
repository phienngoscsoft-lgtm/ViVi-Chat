/// Trạng thái bản quyền của máy chủ on-premise, mirror `LicenseStatusResponse`.
enum LicenseState {
  /// Bản cài chạy từ mã nguồn — không có bản quyền để hiển thị.
  notEnforced,

  /// Còn hạn và chưa tới ngưỡng cảnh báo.
  active,

  /// Còn hạn nhưng dưới 7 ngày.
  expiringSoon,

  /// Đã quá hạn, hệ thống đang chạy nhờ thời gian ân hạn.
  grace;

  static LicenseState fromJson(String? raw) => switch (raw) {
    'ACTIVE' => LicenseState.active,
    'EXPIRING_SOON' => LicenseState.expiringSoon,
    'GRACE' => LicenseState.grace,
    _ => LicenseState.notEnforced,
  };
}

class LicenseStatus {
  const LicenseStatus({
    required this.enforced,
    required this.state,
    required this.customerName,
    required this.expiresAt,
    required this.daysUntilExpiry,
    required this.daysUntilShutdown,
    required this.maxUsers,
    required this.currentUsers,
  });

  final bool enforced;
  final LicenseState state;
  final String? customerName;
  final DateTime? expiresAt;

  /// Số ngày còn lại tới ngày hết hạn; 0 khi đã quá hạn.
  final int daysUntilExpiry;

  /// Số ngày còn lại trước khi máy chủ dừng hẳn (hết ân hạn).
  final int daysUntilShutdown;

  final int? maxUsers;
  final int currentUsers;

  /// Bản cài không thực thi bản quyền, hoặc license còn hạn thoải mái → không
  /// làm phiền người dùng bằng banner.
  bool get needsAttention =>
      enforced &&
      (state == LicenseState.expiringSoon || state == LicenseState.grace);

  static const LicenseStatus none = LicenseStatus(
    enforced: false,
    state: LicenseState.notEnforced,
    customerName: null,
    expiresAt: null,
    daysUntilExpiry: 0,
    daysUntilShutdown: 0,
    maxUsers: null,
    currentUsers: 0,
  );

  factory LicenseStatus.fromJson(Map<String, dynamic> json) => LicenseStatus(
    enforced: json['enforced'] as bool? ?? false,
    state: LicenseState.fromJson(json['status'] as String?),
    customerName: json['customerName'] as String?,
    expiresAt: DateTime.tryParse(json['expiresAt'] as String? ?? ''),
    daysUntilExpiry: (json['daysUntilExpiry'] as num?)?.toInt() ?? 0,
    daysUntilShutdown: (json['daysUntilShutdown'] as num?)?.toInt() ?? 0,
    maxUsers: (json['maxUsers'] as num?)?.toInt(),
    currentUsers: (json['currentUsers'] as num?)?.toInt() ?? 0,
  );
}
