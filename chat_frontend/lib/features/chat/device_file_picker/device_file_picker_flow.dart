import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/device_files_service.dart';
import 'device_file_picker_preferences.dart';
import 'device_file_picker_sheet.dart';
import 'file_access_explainer_sheet.dart';

export 'device_file_picker_sheet.dart'
    show
        BrowseSystemPicker,
        DeviceFilePickerCancelled,
        DeviceFilePickerOutcome,
        DeviceFilesSelected;

/// Điểm vào duy nhất của Feature 034 khi bấm "Tài liệu" trên Android.
///
/// Quyền được kiểm mỗi lần (người dùng thu hồi được bất cứ lúc nào — FR-008).
/// Máy không còn xin được quyền (Android 11+, xem
/// [DeviceFilesService.canRequestAccess]) hoặc chưa có quyền mà đã chọn
/// "Không hỏi lại" thì đi thẳng trình chọn hệ thống;
/// ngược lại hiện màn giải thích cho tới khi người dùng cấp quyền, chọn trình
/// chọn của máy, hoặc đóng.
Future<DeviceFilePickerOutcome> showDeviceFilePickerFlow(
  BuildContext context,
) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final service = container.read(deviceFilesServiceProvider);
  final preferences = container.read(deviceFilePickerPreferencesProvider);

  const cancelled = DeviceFilePickerCancelled();
  final hasAccess = await service.hasAccess();
  if (!context.mounted) return cancelled;
  if (hasAccess) return showDeviceFilePickerSheet(context);
  if (!await service.canRequestAccess()) return const BrowseSystemPicker();
  if (await preferences.skipAccessPrompt()) return const BrowseSystemPicker();

  while (true) {
    if (!context.mounted) return cancelled;
    final result = await showFileAccessExplainerSheet(context);
    if (result.dontAskAgain) await preferences.setSkipAccessPrompt(true);
    switch (result.choice) {
      case null:
        return cancelled;
      case FileAccessChoice.useSystemPicker:
        return const BrowseSystemPicker();
      case FileAccessChoice.allow:
        final granted = await service.requestAccess();
        if (!context.mounted) return cancelled;
        if (granted) return showDeviceFilePickerSheet(context);
        debugPrint('[FILEPICKER] người dùng chưa cấp quyền truy cập tệp');
    }
  }
}
