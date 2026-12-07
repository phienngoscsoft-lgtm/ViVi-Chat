import 'package:chat_frontend/features/chat/device_file_picker/device_file_picker_preferences.dart';
import 'package:chat_frontend/features/chat/device_file_picker/device_file_picker_sheet.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/device_files_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device_file_picker_fakes.dart';

/// Kết quả lần mở gần nhất, ghi lại để test kiểm.
class OutcomeRecorder {
  DeviceFilePickerOutcome? outcome;
}

/// Dựng app tối thiểu có nút "open" gọi [open] và ghi kết quả.
Future<void> pumpPickerHost(
  WidgetTester tester, {
  required FakeDeviceFilesService service,
  required FakeDeviceFilePickerPreferences preferences,
  required OutcomeRecorder recorder,
  required Future<DeviceFilePickerOutcome> Function(BuildContext context) open,
}) async {
  // Màn điện thoại dọc để lưới 3 cột hiện đủ vài hàng.
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        deviceFilesServiceProvider.overrideWithValue(service),
        deviceFilePickerPreferencesProvider.overrideWithValue(preferences),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async => recorder.outcome = await open(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}
