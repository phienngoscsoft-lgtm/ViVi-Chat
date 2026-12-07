import 'dart:io';
import 'dart:typed_data';

import 'package:chat_frontend/services/device_download_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// "Lưu về máy" trên mobile ghi thẳng vào thư mục Tải xuống dùng chung, nơi
/// có sẵn tệp của người dùng và của app khác — tuyệt đối không được ghi đè.
void main() {
  group('numberedFileName', () {
    test('Bản gốc (số 0) → giữ nguyên tên', () {
      expect(numberedFileName('báo cáo.pdf', 0), 'báo cáo.pdf');
    });

    test('Bản thứ n → chèn "(n)" trước đuôi', () {
      expect(numberedFileName('báo cáo.pdf', 2), 'báo cáo (2).pdf');
    });

    test('Tên không có đuôi → gắn "(n)" vào cuối', () {
      expect(numberedFileName('ghi chú', 1), 'ghi chú (1)');
    });
  });

  group('saveBytesWithFreeName', () {
    late Directory downloads;
    final fileBytes = Uint8List.fromList([1, 2, 3]);

    setUp(() async {
      downloads = await Directory.systemTemp.createTemp('downloads_test_');
    });

    tearDown(() async {
      await downloads.delete(recursive: true);
    });

    test('Chưa có tệp trùng tên → lưu đúng tên gốc với đủ nội dung', () async {
      final saved = await saveBytesWithFreeName(
        downloads,
        'hợp đồng.docx',
        fileBytes,
      );

      expect(p.basename(saved.path), 'hợp đồng.docx');
      expect(await saved.readAsBytes(), fileBytes);
    });

    test(
      'Đã có tệp trùng tên → lưu thành "tên (1)", tệp cũ còn nguyên',
      () async {
        // given — người dùng đã có sẵn "hợp đồng.docx" trong Tải xuống
        final existingFile = File(p.join(downloads.path, 'hợp đồng.docx'));
        await existingFile.writeAsString('bản cũ');

        // when
        final saved = await saveBytesWithFreeName(
          downloads,
          'hợp đồng.docx',
          fileBytes,
        );

        // then
        expect(p.basename(saved.path), 'hợp đồng (1).docx');
        expect(
          await existingFile.readAsString(),
          'bản cũ',
          reason: 'không được ghi đè tệp người dùng đã có',
        );
      },
    );

    test('Tên gốc và "(1)" đều bị chiếm → lưu thành "tên (2)"', () async {
      await File(p.join(downloads.path, 'ảnh.jpg')).writeAsString('a');
      await File(p.join(downloads.path, 'ảnh (1).jpg')).writeAsString('b');

      final saved = await saveBytesWithFreeName(
        downloads,
        'ảnh.jpg',
        fileBytes,
      );

      expect(p.basename(saved.path), 'ảnh (2).jpg');
    });

    test('Thư mục không ghi được → ném FileSystemException', () async {
      final missingDirectory = Directory(p.join(downloads.path, 'không có'));

      await expectLater(
        saveBytesWithFreeName(missingDirectory, 'a.pdf', fileBytes),
        throwsA(isA<FileSystemException>()),
      );
    });
  });
}
