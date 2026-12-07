import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

final deviceFilesServiceProvider = Provider<DeviceFilesService>((ref) {
  return DeviceFilesService();
});

/// Một tệp trong bộ nhớ dùng chung của máy (Feature 034).
@immutable
class DeviceFile {
  const DeviceFile({
    required this.uri,
    required this.name,
    required this.sizeBytes,
    required this.modifiedAt,
    this.mime,
  });

  /// Content URI MediaStore — khoá duy nhất, dùng để đọc bytes và tạo thumbnail.
  final String uri;
  final String name;
  final String? mime;
  final int sizeBytes;
  final DateTime modifiedAt;

  factory DeviceFile.fromChannel(Map<Object?, Object?> raw) {
    return DeviceFile(
      uri: raw['uri']! as String,
      name: raw['name']! as String,
      mime: raw['mime'] as String?,
      sizeBytes: (raw['size']! as num).toInt(),
      modifiedAt: DateTime.fromMillisecondsSinceEpoch(
        (raw['modifiedMs']! as num).toInt(),
      ),
    );
  }
}

/// Một trang kết quả. [scanned] là số bản ghi native đã đọc trước khi lọc tệp
/// ẩn — dùng tính offset trang sau; [files] rỗng chưa chắc đã hết.
@immutable
class DeviceFilesPage {
  const DeviceFilesPage({required this.files, required this.scanned});

  final List<DeviceFile> files;
  final int scanned;
}

/// Wrapper quanh kênh `app.chat/device_files` (native: `DeviceFilesChannel.kt`)
/// và quyền đọc tệp. Chỉ Android.
///
/// Contract: specs/034-android-file-picker-sheet/contracts/device-files-channel.md
class DeviceFilesService {
  static const _channel = MethodChannel('app.chat/device_files');

  /// Từ Android 11 (API 30) tài liệu của app khác chỉ đọc được với quyền
  /// "Truy cập tất cả tệp"; trước đó quyền đọc bộ nhớ là đủ.
  static const _allFilesAccessMinSdk = 30;

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  int? _sdkInt;

  Future<DeviceFilesPage> queryFiles({
    required int offset,
    required int limit,
  }) async {
    final raw = await _channel.invokeMapMethod<Object?, Object?>('queryFiles', {
      'offset': offset,
      'limit': limit,
    });
    final files = (raw?['files'] as List<Object?>? ?? const [])
        .cast<Map<Object?, Object?>>()
        .map(DeviceFile.fromChannel)
        .toList();
    return DeviceFilesPage(
      files: files,
      scanned: (raw?['scanned'] as num?)?.toInt() ?? 0,
    );
  }

  /// Đường dẫn JPEG ảnh thu nhỏ đã cache; null khi loại tệp không hỗ trợ hoặc
  /// tạo thất bại.
  Future<String?> thumbnailPath(DeviceFile file, {required int sizePx}) {
    return _channel.invokeMethod<String>('thumbnail', {
      'uri': file.uri,
      'mime': file.mime,
      'modifiedMs': file.modifiedAt.millisecondsSinceEpoch,
      'sizePx': sizePx,
    });
  }

  Future<bool> hasAccess() async {
    final permission = await _accessPermission();
    return (await permission.status).isGranted;
  }

  /// Chỉ Android ≤ 10 còn xin được quyền đọc tệp. Từ Android 11 phải có "Truy
  /// cập tất cả tệp", mà manifest đã gỡ quyền đó vì Google Play không cấp cho
  /// app chat — xin lúc này chỉ mở một trang Cài đặt không bật được.
  Future<bool> canRequestAccess() async =>
      await _sdkIntCached() < _allFilesAccessMinSdk;

  /// Android ≤ 10: hộp thoại xin quyền đọc bộ nhớ của hệ thống.
  Future<bool> requestAccess() async {
    final permission = await _accessPermission();
    return (await permission.request()).isGranted;
  }

  Future<Permission> _accessPermission() async {
    return await _sdkIntCached() >= _allFilesAccessMinSdk
        ? Permission.manageExternalStorage
        : Permission.storage;
  }

  Future<int> _sdkIntCached() async =>
      _sdkInt ??= await _channel.invokeMethod<int>('sdkInt') ?? 0;
}
