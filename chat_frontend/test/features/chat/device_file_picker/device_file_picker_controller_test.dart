import 'dart:async';

import 'package:chat_frontend/features/chat/device_file_picker/device_file_picker_controller.dart';
import 'package:chat_frontend/features/chat/device_file_picker/device_file_picker_preferences.dart';
import 'package:chat_frontend/services/device_files_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device_file_picker_fakes.dart';

const _limitBytes = 200 * 1024 * 1024;

void main() {
  late FakeDeviceFilesService service;
  late FakeDeviceFilePickerPreferences prefs;
  late ProviderContainer container;
  late ProviderSubscription<DeviceFilePickerState> subscription;

  Future<void> openPicker(List<DeviceFile> files) async {
    service = FakeDeviceFilesService(files: files);
    prefs = FakeDeviceFilePickerPreferences();
    container = ProviderContainer(
      overrides: [
        deviceFilesServiceProvider.overrideWithValue(service),
        deviceFilePickerPreferencesProvider.overrideWithValue(prefs),
      ],
    );
    // Giữ provider sống (autoDispose) như khi màn đang mở.
    subscription = container.listen(
      deviceFilePickerControllerProvider,
      (_, _) {},
    );
    await pumpEventQueue();
  }

  DeviceFilePickerController controller() =>
      container.read(deviceFilePickerControllerProvider.notifier);
  DeviceFilePickerState state() =>
      container.read(deviceFilePickerControllerProvider);

  tearDown(() {
    subscription.close();
    container.dispose();
  });

  List<DeviceFile> manyFiles(int count) => [
    for (var i = 0; i < count; i++)
      fakeDeviceFile('file_$i.pdf', minutesAgo: i),
  ];

  group('Nạp danh sách', () {
    test('Lô đầu hiện trước khi các lô sau nạp xong', () async {
      // FR-013: không đợi quét hết bộ nhớ
      service = FakeDeviceFilesService(files: manyFiles(200))
        ..pageGate = Completer<void>();
      prefs = FakeDeviceFilePickerPreferences();
      container = ProviderContainer(
        overrides: [
          deviceFilesServiceProvider.overrideWithValue(service),
          deviceFilePickerPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      subscription = container.listen(
        deviceFilePickerControllerProvider,
        (_, _) {},
      );
      await pumpEventQueue();

      expect(state().loadingFirstPage, isFalse);
      expect(
        state().files,
        hasLength(DeviceFilePickerController.firstPageSize),
      );
      expect(state().loadedAll, isFalse);

      service.pageGate!.complete();
      await pumpEventQueue();

      expect(state().files, hasLength(200));
      expect(state().loadedAll, isTrue);
    });

    test('Offset trang sau tính theo số bản ghi native đã quét', () async {
      await openPicker(manyFiles(100));

      expect(service.queries.first, (offset: 0, limit: 60));
      expect(service.queries[1], (offset: 60, limit: 500));
    });

    test('Lỗi nạp → loadError, không kẹt loading', () async {
      service = FakeDeviceFilesService(failQuery: true);
      prefs = FakeDeviceFilePickerPreferences();
      container = ProviderContainer(
        overrides: [
          deviceFilesServiceProvider.overrideWithValue(service),
          deviceFilePickerPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      subscription = container.listen(
        deviceFilePickerControllerProvider,
        (_, _) {},
      );
      await pumpEventQueue();

      expect(state().loadError, isTrue);
      expect(state().loadingFirstPage, isFalse);
    });
  });

  group('Chọn tệp', () {
    test('Chạm để tích, chạm lại để bỏ — thứ tự tích được giữ', () async {
      // FR-017
      final fileA = fakeDeviceFile('A.pdf');
      final fileB = fakeDeviceFile('B.pdf', minutesAgo: 1);
      final fileC = fakeDeviceFile('C.pdf', minutesAgo: 2);
      await openPicker([fileA, fileB, fileC]);

      controller().toggle(fileC);
      controller().toggle(fileA);
      controller().toggle(fileB);
      controller().toggle(fileA);
      controller().toggle(fileA);

      expect(
        controller().selectedFiles().map((f) => f.name),
        ['C.pdf', 'B.pdf', 'A.pdf'],
        reason: 'A bỏ rồi tích lại nên xuống cuối',
      );
      expect(state().canSend, isTrue);
    });

    test('Tệp thứ 21 bị từ chối vì vượt giới hạn', () async {
      // FR-018
      final files = manyFiles(21);
      await openPicker(files);

      for (final file in files.take(20)) {
        expect(controller().toggle(file), isNull);
      }

      expect(controller().toggle(files[20]), SelectionRejection.limitReached);
      expect(state().selectedUris, hasLength(20));
    });

    test('Tệp quá 200MB không tích được', () async {
      // FR-024
      final oversize = fakeDeviceFile('big.run', sizeBytes: _limitBytes + 1);
      final atLimit = fakeDeviceFile('ok.run', sizeBytes: _limitBytes);
      await openPicker([oversize, atLimit]);

      expect(controller().toggle(oversize), SelectionRejection.oversize);
      expect(controller().toggle(atLimit), isNull);
      expect(controller().selectedFiles().map((f) => f.name), ['ok.run']);
    });

    test('Chưa chọn gì → không gửi được', () async {
      // FR-021
      await openPicker([fakeDeviceFile('A.pdf')]);

      expect(state().canSend, isFalse);
    });
  });

  group('Tìm kiếm & chọn tất cả', () {
    test('Gõ không dấu vẫn khớp tên có dấu', () async {
      // FR-015
      await openPicker([
        fakeDeviceFile('Hợp đồng A.pdf'),
        fakeDeviceFile('Báo giá.xlsx', minutesAgo: 1),
      ]);

      controller().setQuery('HOP dong');

      expect(state().visibleFiles.map((f) => f.name), ['Hợp đồng A.pdf']);
    });

    test('Chọn tất cả chỉ tích tệp hợp lệ trong kết quả lọc', () async {
      // FR-019
      await openPicker([
        fakeDeviceFile('Hợp đồng A.pdf'),
        fakeDeviceFile('Hợp đồng lớn.zip', sizeBytes: _limitBytes + 1),
        fakeDeviceFile('Báo giá.xlsx'),
        fakeDeviceFile('Hợp đồng B.pdf'),
      ]);

      controller().setQuery('hop dong');
      final rejection = controller().selectAllVisible();

      expect(rejection, isNull);
      expect(controller().selectedFiles().map((f) => f.name), [
        'Hợp đồng A.pdf',
        'Hợp đồng B.pdf',
      ]);
    });

    test('Chọn tất cả với hơn 20 tệp → dừng ở 20 và báo giới hạn', () async {
      await openPicker(manyFiles(30));

      expect(controller().selectAllVisible(), SelectionRejection.limitReached);
      expect(state().selectedUris, hasLength(20));
    });

    test('Tệp đã chọn bị bộ lọc ẩn vẫn được gửi', () async {
      // FR-020
      final contract = fakeDeviceFile('Hợp đồng A.pdf');
      await openPicker([contract, fakeDeviceFile('Báo giá.xlsx')]);

      controller().toggle(contract);
      controller().setQuery('bao gia');

      expect(state().visibleFiles.map((f) => f.name), ['Báo giá.xlsx']);
      expect(controller().selectedFiles(), [contract]);
    });

    test('Bỏ chọn gỡ toàn bộ lựa chọn', () async {
      await openPicker(manyFiles(5));
      controller().selectAllVisible();

      controller().clearSelection();

      expect(state().selectedUris, isEmpty);
    });

    test('Đổi dạng hiển thị được lưu và không mất lựa chọn', () async {
      // FR-014
      final file = fakeDeviceFile('A.pdf');
      await openPicker([file]);
      controller().toggle(file);

      await controller().toggleViewMode();

      expect(state().viewMode, DeviceFileViewMode.list);
      expect(prefs.mode, DeviceFileViewMode.list);
      expect(state().selectedUris, [file.uri]);
    });
  });
}
