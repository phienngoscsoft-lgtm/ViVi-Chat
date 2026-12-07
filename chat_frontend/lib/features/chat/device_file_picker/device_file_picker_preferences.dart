import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum DeviceFileViewMode { grid, list }

final deviceFilePickerPreferencesProvider =
    Provider<DeviceFilePickerPreferences>((ref) {
      return SharedPrefsDeviceFilePickerPreferences();
    });

/// Tuỳ chọn của màn chọn tệp — thuộc về thiết bị (quyền hệ thống là của máy),
/// không gắn với tài khoản đăng nhập.
abstract interface class DeviceFilePickerPreferences {
  Future<DeviceFileViewMode> viewMode();
  Future<void> setViewMode(DeviceFileViewMode mode);

  /// Người dùng đã chọn "Không hỏi lại" ở màn giải thích quyền (FR-007).
  Future<bool> skipAccessPrompt();
  Future<void> setSkipAccessPrompt(bool skip);
}

class SharedPrefsDeviceFilePickerPreferences
    implements DeviceFilePickerPreferences {
  static const _viewModeKey = 'device_file_picker.view_mode';
  static const _skipAccessPromptKey = 'device_file_picker.skip_access_prompt';

  @override
  Future<DeviceFileViewMode> viewMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_viewModeKey) == DeviceFileViewMode.list.name
        ? DeviceFileViewMode.list
        : DeviceFileViewMode.grid;
  }

  @override
  Future<void> setViewMode(DeviceFileViewMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_viewModeKey, mode.name);
  }

  @override
  Future<bool> skipAccessPrompt() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_skipAccessPromptKey) ?? false;
  }

  @override
  Future<void> setSkipAccessPrompt(bool skip) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_skipAccessPromptKey, skip);
  }
}
