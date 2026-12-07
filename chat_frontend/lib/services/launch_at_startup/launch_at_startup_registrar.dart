import 'dart:io' as io;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:launch_at_startup/launch_at_startup.dart';

import 'windows_startup_registry_io.dart'
    if (dart.library.html) 'windows_startup_registry_web.dart';

/// Đăng ký app tự chạy khi người dùng đăng nhập máy.
abstract interface class LaunchAtStartupRegistrar {
  /// Gọi lúc mở app với lựa chọn đã lưu. Trả về trạng thái THẬT sau khi đối
  /// chiếu để công tắc trong Cài đặt hiện đúng.
  Future<bool> reconcile({required bool savedPreference});

  /// Người dùng bật/tắt trong Cài đặt. Lỗi thì ném ra để nơi gọi trả công tắc
  /// về như cũ.
  Future<void> setEnabled(bool enabled);
}

final launchAtStartupRegistrarProvider = Provider<LaunchAtStartupRegistrar>(
  (ref) => _registrarForThisPlatform(),
);

LaunchAtStartupRegistrar _registrarForThisPlatform() {
  if (kIsWeb) return const _NoLaunchAtStartup();
  if (io.Platform.isWindows) {
    return WindowsStartupRegistrar(
      registry: createWindowsStartupRegistry(),
      executablePath: io.Platform.resolvedExecutable,
    );
  }
  if (io.Platform.isMacOS) {
    return const _ReapplyingRegistrar(_setMacOSLaunchAtStartup);
  }
  if (io.Platform.isLinux) {
    launchAtStartup.setup(
      appName: _linuxAutostartName,
      appPath: io.Platform.resolvedExecutable,
    );
    return const _ReapplyingRegistrar(_setLinuxLaunchAtStartup);
  }
  return const _NoLaunchAtStartup();
}

/// Web và điện thoại: không có khái niệm tự chạy, Cài đặt cũng ẩn công tắc.
class _NoLaunchAtStartup implements LaunchAtStartupRegistrar {
  const _NoLaunchAtStartup();

  @override
  Future<bool> reconcile({required bool savedPreference}) async =>
      savedPreference;

  @override
  Future<void> setEnabled(bool enabled) async {}
}

/// macOS / Linux: app không đọc được lựa chọn nào khác ngoài lựa chọn đã lưu,
/// nên coi nó là chuẩn và ghi lại mỗi lần mở app (đường dẫn exe có thể đã đổi
/// sau khi cập nhật).
class _ReapplyingRegistrar implements LaunchAtStartupRegistrar {
  const _ReapplyingRegistrar(this._apply);

  final Future<void> Function(bool enabled) _apply;

  @override
  Future<bool> reconcile({required bool savedPreference}) async {
    await _apply(savedPreference);
    return savedPreference;
  }

  @override
  Future<void> setEnabled(bool enabled) => _apply(enabled);
}

/// Tên file `.desktop` trong `~/.config/autostart` — giữ tên cũ để máy đã bật
/// sẵn không bị sót một mục trùng.
const _linuxAutostartName = 'SYNC';

Future<void> _setLinuxLaunchAtStartup(bool enabled) async {
  if (enabled) {
    await launchAtStartup.enable();
  } else {
    await launchAtStartup.disable();
  }
}

Future<void> _setMacOSLaunchAtStartup(bool enable) async {
  try {
    final home = io.Platform.environment['HOME'];
    if (home == null) return;
    final plistDir = io.Directory('$home/Library/LaunchAgents');
    if (!await plistDir.exists()) {
      await plistDir.create(recursive: true);
    }
    final plistFile = io.File('${plistDir.path}/com.app.chat.plist');

    if (enable) {
      final appPath = io.Platform.resolvedExecutable;
      final content =
          '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>Label</key>
\t<string>com.app.chat</string>
\t<key>ProgramArguments</key>
\t<array>
\t\t<string>$appPath</string>
\t</array>
\t<key>RunAtLoad</key>
\t<true/>
</dict>
</plist>
''';
      await plistFile.writeAsString(content);
    } else {
      if (await plistFile.exists()) {
        await plistFile.delete();
      }
    }
  } catch (e) {
    debugPrint('Failed to set macOS launch at startup: $e');
  }
}

/// Hai giá trị registry HKCU làm nên một mục tự chạy của Windows. Tách khỏi
/// [WindowsStartupRegistrar] để kiểm được logic trên máy không phải Windows.
abstract interface class StartupRegistry {
  /// Lệnh chạy trong khoá `Run`.
  String? readCommand(String entryName);

  void writeCommand(String entryName, String command);

  /// Cờ bật/tắt Task Manager ghi trong `StartupApproved\Run`.
  Uint8List? readApproval(String entryName);

  void writeApproval(String entryName, Uint8List approval);

  /// Xoá cả lệnh chạy lẫn cờ bật/tắt.
  void remove(String entryName);
}

/// Tự chạy khi đăng nhập Windows qua khoá `Run` của HKCU.
///
/// Khác macOS/Linux ở chỗ người dùng còn bật/tắt được mục này ngay trong Task
/// Manager → Startup, và lựa chọn đó nằm riêng ở `StartupApproved`. Vì vậy
/// trạng thái THẬT là của registry: mở app chỉ đọc lên, không bao giờ tự bật
/// lại thứ người dùng đã tắt ở đó.
class WindowsStartupRegistrar implements LaunchAtStartupRegistrar {
  WindowsStartupRegistrar({
    required StartupRegistry registry,
    required String executablePath,
  }) : _registry = registry,
       _executablePath = executablePath;

  /// Giữ tên cũ "SYNC": đổi tên thì máy đã bật sẵn mất mục khởi động. Bộ cài
  /// (`installer/sync.iss`) dọn đúng tên này khi gỡ app.
  static const entryName = 'SYNC';

  /// Tên exe của các bản trước — mục do chúng ghi vẫn là của app này.
  static const _legacyExecutableNames = {'sync.exe'};

  final StartupRegistry _registry;
  final String _executablePath;

  /// Có ngoặc kép: thư mục cài theo người dùng thường có dấu cách
  /// (`C:\Users\Nguyen Van A\...\NovaChat\`), thiếu ngoặc thì Windows phải
  /// đoán exe kết thúc ở dấu cách nào.
  String get _command => '"$_executablePath"';

  @override
  Future<bool> reconcile({required bool savedPreference}) async {
    final command = _registry.readCommand(entryName);
    if (command == null || !_pointsToThisApp(command)) return false;
    // Mục do bản cũ ghi (exe đã đổi tên, chưa có ngoặc kép) → trỏ lại exe hiện
    // tại. KHÔNG đụng cờ StartupApproved: đó là lựa chọn của người dùng.
    if (command != _command) _registry.writeCommand(entryName, _command);
    return _isAllowedByUser(_registry.readApproval(entryName));
  }

  @override
  Future<void> setEnabled(bool enabled) async {
    if (enabled) {
      _registry.writeCommand(entryName, _command);
      // Bật trong app là lựa chọn mới nhất → gỡ luôn dấu "đã tắt" mà Task
      // Manager có thể để lại, nếu không mục có trong Run mà vẫn không chạy.
      _registry.writeApproval(entryName, _allowedApproval());
      return;
    }
    final command = _registry.readCommand(entryName);
    if (command != null && !_pointsToThisApp(command)) return;
    _registry.remove(entryName);
  }

  /// "SYNC" là tên chung chung — mục trùng tên của phần mềm khác thì để yên.
  bool _pointsToThisApp(String command) {
    final fileName = _fileNameOf(_executableIn(command)).toLowerCase();
    return fileName == _fileNameOf(_executablePath).toLowerCase() ||
        _legacyExecutableNames.contains(fileName);
  }

  static String _executableIn(String command) {
    final trimmed = command.trim();
    if (!trimmed.startsWith('"')) return trimmed;
    final closingQuote = trimmed.indexOf('"', 1);
    return closingQuote == -1
        ? trimmed.substring(1)
        : trimmed.substring(1, closingQuote);
  }

  static String _fileNameOf(String path) =>
      path.substring(path.lastIndexOf(r'\') + 1);

  /// Byte đầu của cờ StartupApproved: chẵn = được chạy, lẻ = người dùng đã tắt
  /// trong Task Manager. Không có cờ nghĩa là chưa ai tắt.
  static bool _isAllowedByUser(Uint8List? approval) =>
      approval == null || approval.isEmpty || approval.first.isEven;

  /// 12 byte đúng khuôn Task Manager ghi; byte đầu 2 = được chạy.
  static Uint8List _allowedApproval() => Uint8List(12)..[0] = 2;
}
