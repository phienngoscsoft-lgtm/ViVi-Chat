import 'package:chat_frontend/features/chat/device_file_picker/device_file_picker_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device_file_picker_fakes.dart';
import 'device_file_picker_test_app.dart';

void main() {
  late FakeDeviceFilesService service;
  late FakeDeviceFilePickerPreferences preferences;
  late OutcomeRecorder recorder;

  Future<void> startFlow(WidgetTester tester) async {
    recorder = OutcomeRecorder();
    await pumpPickerHost(
      tester,
      service: service,
      preferences: preferences,
      recorder: recorder,
      open: showDeviceFilePickerFlow,
    );
  }

  setUp(() {
    service = FakeDeviceFilesService(files: [fakeDeviceFile('A.pdf')]);
    preferences = FakeDeviceFilePickerPreferences();
  });

  testWidgets('Đã có quyền → mở thẳng màn chọn tệp', (tester) async {
    // FR-001
    await startFlow(tester);

    expect(find.text('Gần đây'), findsOneWidget);
    expect(find.text('Cho phép truy cập tệp'), findsNothing);
  });

  testWidgets('Chưa có quyền → màn giải thích với đủ lựa chọn', (tester) async {
    // US2-1
    service.access = false;

    await startFlow(tester);

    expect(find.text('Cho phép truy cập tệp'), findsOneWidget);
    expect(find.text('Bật quyền'), findsOneWidget);
    expect(find.text('Dùng trình chọn của máy'), findsOneWidget);
    expect(find.text('Không hỏi lại'), findsOneWidget);
  });

  testWidgets(
    'Android 11+ không xin được quyền → đi thẳng trình chọn hệ thống, không hiện màn giải thích',
    (tester) async {
      // Bản Google Play không khai báo "Truy cập tất cả tệp"
      service
        ..access = false
        ..canRequest = false;

      await startFlow(tester);

      expect(find.text('Cho phép truy cập tệp'), findsNothing);
      expect(service.requestCount, 0);
      expect(recorder.outcome, isA<BrowseSystemPicker>());
    },
  );

  testWidgets('Bật quyền thành công → màn chọn tệp tự hiện', (tester) async {
    // US2-2
    service
      ..access = false
      ..grantOnRequest = true;
    await startFlow(tester);

    await tester.tap(find.text('Bật quyền'));
    await tester.pumpAndSettle();

    expect(service.requestCount, 1);
    expect(find.text('Gần đây'), findsOneWidget);
  });

  testWidgets('Quay lại mà chưa bật quyền → vẫn ở màn giải thích', (
    tester,
  ) async {
    // US2-3
    service.access = false;
    await startFlow(tester);

    await tester.tap(find.text('Bật quyền'));
    await tester.pumpAndSettle();

    expect(find.text('Cho phép truy cập tệp'), findsOneWidget);
    expect(recorder.outcome, isNull);
  });

  testWidgets('"Dùng trình chọn của máy" → trình chọn hệ thống', (
    tester,
  ) async {
    // US2-4
    service.access = false;
    await startFlow(tester);

    await tester.tap(find.text('Dùng trình chọn của máy'));
    await tester.pumpAndSettle();

    expect(recorder.outcome, isA<BrowseSystemPicker>());
  });

  testWidgets(
    'Tích "Không hỏi lại" được lưu; lần sau đi thẳng trình chọn hệ thống',
    (tester) async {
      // US2-5, FR-007
      service.access = false;
      await startFlow(tester);

      await tester.tap(find.text('Không hỏi lại'));
      await tester.pump();
      await tester.tap(find.text('Dùng trình chọn của máy'));
      await tester.pumpAndSettle();
      expect(preferences.skip, isTrue);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Cho phép truy cập tệp'), findsNothing);
      expect(recorder.outcome, isA<BrowseSystemPicker>());
    },
  );

  testWidgets(
    'Đã "Không hỏi lại" nhưng sau đó tự bật quyền → dùng lại màn chọn',
    (tester) async {
      // US2-5
      preferences.skip = true;

      await startFlow(tester);

      expect(find.text('Gần đây'), findsOneWidget);
    },
  );
}
