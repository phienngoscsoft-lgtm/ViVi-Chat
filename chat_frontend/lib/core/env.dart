class Env {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8080',
  );

  /// Địa chỉ realtime truyền lúc chạy (`--dart-define-from-file=env/*.json`).
  ///
  /// Mặc định RỖNG là có chủ đích: rỗng nghĩa là "không ai cấu hình", và khi đó
  /// app nghe theo địa chỉ máy chủ trả về. Xem `services/centrifugo_ws_url.dart`
  /// để biết khi nào giá trị này được dùng — bản release thì không.
  static const String centrifugoWsUrl = String.fromEnvironment(
    'CENTRIFUGO_WS_URL',
  );

  /// Trang chính sách quyền riêng tư của khách hàng. Google Play bắt buộc mở
  /// được trang này từ trong app (tab Giới thiệu). Rỗng → ẩn mục đó, vì mỗi
  /// khách on-premise có trang riêng (hoặc chưa có).
  static const String privacyPolicyUrl = String.fromEnvironment(
    'PRIVACY_POLICY_URL',
  );

  /// Sửa đổi URL nếu chứa localhost/127.0.0.1 sang host của API_BASE_URL
  /// để thiết bị ảo Android hoặc thiết bị thật tải được ảnh/file.
  ///
  /// Feature 016 — KHÔNG BAO GIỜ rewrite presigned URL (query chứa `X-Amz-`):
  /// chữ ký S3 V4 ký cả Host, đổi host là chữ ký vô hiệu → storage trả 403.
  /// Với presigned URL, host đúng phải cấu hình từ backend qua
  /// `APP_STORAGE_PUBLIC_BASE_URL` (đặt LAN IP khi chạy thiết bị ảo/thật).
  static String fixLocalhost(String url) {
    if (url.contains('X-Amz-')) {
      return url;
    }
    try {
      final apiUri = Uri.parse(apiBaseUrl);
      final apiHost = apiUri.host;

      // Nếu host của API không rỗng và không phải localhost/127.0.0.1
      if (apiHost.isNotEmpty &&
          apiHost != 'localhost' &&
          apiHost != '127.0.0.1') {
        return url
            .replaceAll('localhost', apiHost)
            .replaceAll('127.0.0.1', apiHost);
      }
    } catch (_) {
      // Bỏ qua lỗi parse và trả về url gốc
    }
    return url;
  }
}
