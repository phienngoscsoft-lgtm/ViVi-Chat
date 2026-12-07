import 'dart:typed_data';

import 'package:win32_registry/win32_registry.dart';

import 'launch_at_startup_registrar.dart';

StartupRegistry createWindowsStartupRegistry() => _Win32StartupRegistry();

class _Win32StartupRegistry implements StartupRegistry {
  static const _runPath = r'Software\Microsoft\Windows\CurrentVersion\Run';

  /// Task Manager ghi lựa chọn bật/tắt của người dùng vào đây, tách khỏi Run.
  static const _approvalPath =
      r'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run';

  @override
  String? readCommand(String entryName) =>
      _withKey(_runPath, (key) => key.getStringValue(entryName));

  @override
  void writeCommand(String entryName, String command) => _withKey(
    _runPath,
    (key) => key.createValue(RegistryValue.string(entryName, command)),
  );

  @override
  Uint8List? readApproval(String entryName) =>
      _withKey(_approvalPath, (key) => key.getBinaryValue(entryName));

  @override
  void writeApproval(String entryName, Uint8List approval) => _withKey(
    _approvalPath,
    (key) => key.createValue(RegistryValue.binary(entryName, approval)),
  );

  @override
  void remove(String entryName) {
    for (final path in const [_runPath, _approvalPath]) {
      _withKey(path, (key) {
        if (key.getValue(entryName) != null) key.deleteValue(entryName);
      });
    }
  }

  /// Mở (chưa có thì tạo) một khoá dưới HKCU rồi đóng ngay: hồ sơ người dùng
  /// mới chưa có sẵn khoá StartupApproved\Run.
  T _withKey<T>(String path, T Function(RegistryKey key) action) {
    final currentUser = Registry.currentUser;
    try {
      final key = currentUser.createKey(path);
      try {
        return action(key);
      } finally {
        key.close();
      }
    } finally {
      currentUser.close();
    }
  }
}
