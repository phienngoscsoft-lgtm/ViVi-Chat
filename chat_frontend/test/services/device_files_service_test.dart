import 'package:chat_frontend/services/device_files_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.chat/device_files');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void mockChannel(Future<Object?> Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(channel, handler);
  }

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('queryFiles', () {
    test('Parse trang tệp: mime có thể null, modifiedMs → DateTime', () async {
      mockChannel((call) async {
        expect(call.method, 'queryFiles');
        expect(call.arguments, {'offset': 60, 'limit': 500});
        return {
          'scanned': 2,
          'files': [
            {
              'uri': 'content://media/external/file/7',
              'name': 'Hợp đồng A.pdf',
              'mime': 'application/pdf',
              'size': 1024,
              'modifiedMs': 1789450000000,
            },
            {
              'uri': 'content://media/external/file/6',
              'name': 'backup.run',
              'mime': null,
              'size': 2048,
              'modifiedMs': 1789440000000,
            },
          ],
        };
      });

      final page = await DeviceFilesService().queryFiles(
        offset: 60,
        limit: 500,
      );

      expect(page.scanned, 2);
      expect(page.files.map((f) => f.name), ['Hợp đồng A.pdf', 'backup.run']);
      expect(page.files[1].mime, isNull);
      expect(page.files[0].sizeBytes, 1024);
      expect(
        page.files[0].modifiedAt,
        DateTime.fromMillisecondsSinceEpoch(1789450000000),
      );
    });

    test(
      'Trang toàn tệp ẩn: files rỗng nhưng scanned > 0 (chưa phải hết)',
      () async {
        mockChannel((_) async => {'scanned': 500, 'files': <Object?>[]});

        final page = await DeviceFilesService().queryFiles(
          offset: 0,
          limit: 500,
        );

        expect(page.files, isEmpty);
        expect(page.scanned, 500);
      },
    );
  });

  test('thumbnailPath: native trả null → null, không ném lỗi', () async {
    mockChannel((call) async {
      expect(call.method, 'thumbnail');
      expect(call.arguments['sizePx'], 256);
      return null;
    });
    final file = DeviceFile(
      uri: 'content://media/external/file/1',
      name: 'x.zip',
      sizeBytes: 10,
      modifiedAt: DateTime(2026),
    );

    final path = await DeviceFilesService().thumbnailPath(file, sizePx: 256);

    expect(path, isNull);
  });
}
