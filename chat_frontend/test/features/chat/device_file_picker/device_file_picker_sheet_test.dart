import 'package:chat_frontend/features/chat/device_file_picker/device_file_picker_preferences.dart';
import 'package:chat_frontend/features/chat/device_file_picker/device_file_picker_sheet.dart';
import 'package:chat_frontend/features/chat/device_file_picker/device_file_tile.dart';
import 'package:chat_frontend/services/device_files_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device_file_picker_fakes.dart';
import 'device_file_picker_test_app.dart';

void main() {
  late OutcomeRecorder recorder;

  Future<void> openSheet(
    WidgetTester tester,
    List<DeviceFile> files, {
    DeviceFileViewMode viewMode = DeviceFileViewMode.grid,
  }) async {
    recorder = OutcomeRecorder();
    await pumpPickerHost(
      tester,
      service: FakeDeviceFilesService(files: files),
      preferences: FakeDeviceFilePickerPreferences(mode: viewMode),
      recorder: recorder,
      open: showDeviceFilePickerSheet,
    );
  }

  Finder sendButton(int count) =>
      find.widgetWithText(FilledButton, 'Gửi ($count)');

  group('Chọn và gửi', () {
    testWidgets('Hiện tiêu đề "Gần đây", tệp mới nhất đứng đầu', (
      tester,
    ) async {
      // US1-1
      await openSheet(tester, [
        fakeDeviceFile('moi_nhat.pdf'),
        fakeDeviceFile('cu_hon.docx', minutesAgo: 10),
      ]);

      expect(find.text('Gần đây'), findsOneWidget);
      final tiles = tester.widgetList<DeviceFileGridTile>(
        find.byType(DeviceFileGridTile),
      );
      expect(tiles.first.file.name, 'moi_nhat.pdf');
    });

    testWidgets('Chưa chọn → nút "Gửi (0)" bị vô hiệu hoá', (tester) async {
      // US1-3
      await openSheet(tester, [fakeDeviceFile('A.pdf')]);

      expect(tester.widget<FilledButton>(sendButton(0)).onPressed, isNull);
    });

    testWidgets('Chạm tệp → "Gửi (1)"; chạm lại → "Gửi (0)"', (tester) async {
      // US1-2
      await openSheet(tester, [fakeDeviceFile('A.pdf')]);

      await tester.tap(find.text('A.pdf'));
      await tester.pump();
      expect(sendButton(1), findsOneWidget);

      await tester.tap(find.text('A.pdf'));
      await tester.pump();
      expect(sendButton(0), findsOneWidget);
    });

    testWidgets('Gửi trả về các tệp theo đúng thứ tự đã tích', (tester) async {
      // US1-4
      await openSheet(tester, [
        fakeDeviceFile('A.pdf'),
        fakeDeviceFile('B.pdf', minutesAgo: 1),
        fakeDeviceFile('C.pdf', minutesAgo: 2),
      ]);

      await tester.tap(find.text('C.pdf'));
      await tester.tap(find.text('A.pdf'));
      await tester.pump();
      await tester.tap(sendButton(2));
      await tester.pumpAndSettle();

      final outcome = recorder.outcome;
      expect(outcome, isA<DeviceFilesSelected>());
      expect((outcome! as DeviceFilesSelected).files.map((f) => f.name), [
        'C.pdf',
        'A.pdf',
      ]);
    });

    testWidgets('Bấm đóng → cancelled, không gửi gì', (tester) async {
      // US1-5
      await openSheet(tester, [fakeDeviceFile('A.pdf')]);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(recorder.outcome, isA<DeviceFilePickerCancelled>());
    });
  });

  testWidgets('Tệp quá 200MB hiện mờ và chạm không tích được', (tester) async {
    // US3-1, US3-2
    await openSheet(tester, [
      fakeDeviceFile('big.run', sizeBytes: 250 * 1024 * 1024),
    ]);

    final opacity = tester.widget<Opacity>(
      find.ancestor(of: find.text('big.run'), matching: find.byType(Opacity)),
    );
    expect(opacity.opacity, lessThan(1));

    await tester.tap(find.text('big.run'));
    await tester.pump();

    expect(sendButton(0), findsOneWidget);
    expect(find.textContaining('vượt quá 200MB'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  group('Tìm kiếm, dạng hiển thị', () {
    testWidgets('Chuyển sang danh sách giữ nguyên lựa chọn', (tester) async {
      // US4-3
      await openSheet(tester, [fakeDeviceFile('A.pdf')]);
      await tester.tap(find.text('A.pdf'));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.view_list));
      await tester.pump();

      expect(find.byType(DeviceFileListTile), findsOneWidget);
      expect(sendButton(1), findsOneWidget);
    });

    testWidgets('Tìm không ra → "Không tìm thấy tệp" kèm "Duyệt thêm…"', (
      tester,
    ) async {
      // US4-2
      await openSheet(tester, [fakeDeviceFile('A.pdf')]);

      await tester.enterText(find.byType(TextField), 'khong co');
      await tester.pump();

      expect(find.text('Không tìm thấy tệp'), findsOneWidget);
      expect(find.text('Duyệt thêm…'), findsOneWidget);
    });

    testWidgets('Máy không có tệp → "Chưa có tệp nào"', (tester) async {
      await openSheet(tester, const []);

      expect(find.text('Chưa có tệp nào'), findsOneWidget);
    });
  });

  testWidgets('"Duyệt thêm…" → mở trình chọn hệ thống', (tester) async {
    // US5-1
    await openSheet(tester, [fakeDeviceFile('A.pdf')]);

    await tester.tap(find.text('Duyệt thêm…'));
    await tester.pumpAndSettle();

    expect(recorder.outcome, isA<BrowseSystemPicker>());
  });
}
