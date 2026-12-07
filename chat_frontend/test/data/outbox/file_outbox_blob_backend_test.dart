import 'dart:io';
import 'dart:typed_data';

import 'package:chat_frontend/data/outbox/outbox_blob_backend_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  late FileOutboxBlobBackend backend;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('outbox_blobs_test');
    backend = FileOutboxBlobBackend(directory);
  });

  tearDown(() => directory.delete(recursive: true));

  test('Ghi rồi đọc lại → đúng nguyên bytes', () async {
    final fileBytes = Uint8List.fromList(List.generate(1000, (i) => i % 256));

    await backend.put('c_1', fileBytes);

    expect(await backend.get('c_1'), fileBytes);
  });

  test('Ghi xong không để lại tệp .partial', () async {
    await backend.put('c_1', Uint8List.fromList([1, 2, 3]));

    final names = directory.listSync().map((e) => e.uri.pathSegments.last);
    expect(names, ['c_1']);
  });

  test('Khoá chưa từng ghi → null', () async {
    expect(await backend.get('missing'), isNull);
  });

  test('Xoá → đọc lại ra null; xoá khoá không tồn tại không ném lỗi', () async {
    await backend.put('c_1', Uint8List.fromList([1]));

    await backend.delete('c_1');
    await backend.delete('missing');

    expect(await backend.get('c_1'), isNull);
  });
}
