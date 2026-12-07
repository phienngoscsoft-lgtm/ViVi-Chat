import 'dart:io' as io;
import 'package:flutter/foundation.dart';

/// Logger chẩn đoán TẠM THỜI ghi ra file để đọc trên bản release desktop
/// (không có console để xem debugPrint). Ghi `sync_diag.log` ngay cạnh file
/// thực thi (cùng thư mục NovaChat.exe) cho dễ tìm.
///
/// CHỈ dùng để gỡ lỗi luồng thông báo desktop — gỡ bỏ sau khi xong.
class DiagLog {
  static io.File? _file;
  static bool _initialized = false;

  static void _ensure() {
    if (_initialized) return;
    _initialized = true;
    if (kIsWeb) return;
    try {
      // Trong `flutter test`, resolvedExecutable trỏ tới binary của Dart/Flutter
      // SDK — ghi log ở đó chỉ tạo rác trong thư mục SDK. Log này chỉ có ý nghĩa
      // trên bản desktop thật.
      if (io.Platform.environment.containsKey('FLUTTER_TEST')) return;
      final exeDir = io.File(io.Platform.resolvedExecutable).parent.path;
      _file = io.File('$exeDir${io.Platform.pathSeparator}sync_diag.log');
    } catch (_) {
      _file = null;
    }
  }

  /// Đường dẫn file log (để hiển thị cho người dùng biết mở ở đâu).
  static String? get filePath {
    _ensure();
    return _file?.path;
  }

  /// Thư mục chứa file log — nơi đặt các file chẩn đoán khác (xem
  /// `StartupGuard`) để người dùng chỉ phải tìm một chỗ.
  static String? get directory {
    final override = _testDirectoryOverride;
    if (override != null) return override;
    _ensure();
    return _file?.parent.path;
  }

  static String? _testDirectoryOverride;

  /// Trỏ [directory] vào thư mục tạm để test `StartupGuard` không đụng đĩa thật
  /// (bản test luôn bỏ qua ghi log — xem [_ensure]). Truyền `null` để gỡ.
  @visibleForTesting
  static void overrideDirectoryForTesting(String? path) {
    _testDirectoryOverride = path;
  }

  /// Ghi một dòng log kèm mốc thời gian. Fire-and-forget, nuốt mọi lỗi IO để
  /// không bao giờ làm gãy luồng chính.
  static void log(String message) {
    debugPrint(message);
    if (kIsWeb) return;
    _ensure();
    final file = _file;
    if (file == null) return;
    try {
      final ts = DateTime.now().toIso8601String();
      file.writeAsStringSync(
        '$ts  $message\n',
        mode: io.FileMode.append,
        flush: true,
      );
    } catch (_) {
      // bỏ qua lỗi ghi log
    }
  }
}
