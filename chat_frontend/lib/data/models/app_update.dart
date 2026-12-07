/// Kết luận của backend về việc bản app đang chạy đã cũ hay chưa.
///
/// Phép so sánh phiên bản do backend làm, không phải client: mỗi bản app cũ mang
/// theo quy tắc của thời điểm nó được build và không sửa được nữa, nên nếu để
/// client tự quyết thì mọi thay đổi quy tắc chỉ có tác dụng với người đã cập nhật
/// — đúng nhóm không cần tới nó.
class AppUpdateStatus {
  final String platform;
  final String latestVersionName;
  final int latestVersionCode;

  /// Có bản mới hơn bản đang chạy.
  final bool updateAvailable;

  /// Bản đang chạy đã hết hỗ trợ (backend đổi API kiểu phá vỡ tương thích) —
  /// người dùng không thể bỏ qua.
  final bool updateRequired;

  /// Nơi tải bản cài. `null` với iOS vì chỉ đi qua TestFlight/App Store.
  final String? downloadUrl;

  final String? releaseNotes;

  const AppUpdateStatus({
    required this.platform,
    required this.latestVersionName,
    required this.latestVersionCode,
    required this.updateAvailable,
    required this.updateRequired,
    this.downloadUrl,
    this.releaseNotes,
  });

  factory AppUpdateStatus.fromJson(Map<String, dynamic> json) {
    return AppUpdateStatus(
      platform: json['platform'] as String? ?? '',
      latestVersionName: json['latestVersionName'] as String? ?? '',
      latestVersionCode: (json['latestVersionCode'] as num?)?.toInt() ?? 0,
      updateAvailable: json['updateAvailable'] as bool? ?? false,
      updateRequired: json['updateRequired'] as bool? ?? false,
      downloadUrl: json['downloadUrl'] as String?,
      releaseNotes: json['releaseNotes'] as String?,
    );
  }
}
