import 'package:connectivity_plus/connectivity_plus.dart';

/// Thiết bị này có giao diện mạng nào đang bật không (Wi-Fi, di động, Ethernet…).
///
/// Chỉ trả lời được câu hỏi hẹp đó: có đường ra hay không. Đường ấy có dẫn tới
/// máy chủ hay không là việc của [ServerHealthRepository]. Tách thành lớp riêng
/// để phần chẩn đoán thay được bằng bản giả khi viết test.
class DeviceNetworkStatus {
  final Connectivity _connectivity;

  DeviceNetworkStatus({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  /// Phát mỗi khi hệ điều hành báo mạng đổi (bật/tắt Wi-Fi, chuyển 4G…).
  Stream<void> get changes => _connectivity.onConnectivityChanged;

  /// `false` khi mọi giao diện mạng đều tắt/rớt.
  ///
  /// Khi không hỏi được hệ điều hành, trả `true`: thà để phép thử máy chủ quyết
  /// định còn hơn báo sai cho người dùng là họ mất mạng.
  Future<bool> hasNetworkInterface() async {
    try {
      final results = await _connectivity.checkConnectivity();
      return results.isNotEmpty &&
          !results.every((r) => r == ConnectivityResult.none);
    } catch (_) {
      return true;
    }
  }
}
