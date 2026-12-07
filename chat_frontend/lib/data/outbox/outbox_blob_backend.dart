import 'dart:typed_data';

export 'outbox_blob_backend_io.dart'
    if (dart.library.html) 'outbox_blob_backend_web.dart';

/// Nơi lưu bền bytes tệp chờ gửi — mỗi nền tảng một cài đặt:
/// - io (Android/iOS/desktop): tệp thường trong thư mục riêng của app.
/// - web: Hive `LazyBox` (IndexedDB) có mã hoá.
///
/// Hàm mở/xoá theo tài khoản (`openOutboxBlobBackend`,
/// `deleteOutboxBlobBackend`) do file nền tảng được export ở trên cung cấp.
abstract interface class OutboxBlobBackend {
  Future<void> put(String key, Uint8List bytes);
  Future<Uint8List?> get(String key);
  Future<void> delete(String key);
  Future<void> close();
}
