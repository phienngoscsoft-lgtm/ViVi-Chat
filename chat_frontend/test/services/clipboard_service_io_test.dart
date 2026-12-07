@TestOn('vm')
library;

import 'dart:io';

import 'package:chat_frontend/services/clipboard_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ảnh clipboard trên Windows là BMP nằm trong tệp tạm nên nhánh này chạy
/// đường khác hẳn (đọc tệp + mã hoá lại PNG) — không mock bằng bytes được.
final _skipOnWindows = Platform.isWindows
    ? 'Windows trả ảnh clipboard qua tệp tạm, cần smoke tay'
    : null;

final _skipChmodOnWindows = Platform.isWindows
    ? 'Dựng tệp không đọc được bằng chmod, Windows không có'
    : null;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pasteboardChannel = MethodChannel('pasteboard');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Directory tempDir;

  /// Giả lập clipboard hệ điều hành: [filePaths] là các tệp người dùng copy ở
  /// Explorer/Finder, [imageBytes] là ảnh bitmap (chụp màn hình, copy ảnh
  /// trong trình duyệt).
  void mockSystemClipboard({
    List<String> filePaths = const [],
    Uint8List? imageBytes,
  }) {
    messenger.setMockMethodCallHandler(pasteboardChannel, (call) async {
      switch (call.method) {
        case 'files':
          return filePaths;
        case 'image':
          return imageBytes;
        default:
          return null;
      }
    });
  }

  /// Plugin chưa đăng ký (chạy trên nền tảng không hỗ trợ, hoặc build thiếu).
  void mockMissingPlugin() {
    messenger.setMockMethodCallHandler(pasteboardChannel, null);
  }

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('clipboard_service_test');
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(pasteboardChannel, null);
    tempDir.deleteSync(recursive: true);
  });

  File writeTempFile(String name, List<int> bytes) {
    return File('${tempDir.path}/$name')..writeAsBytesSync(bytes);
  }

  group('readClipboardFiles — đọc ảnh/tệp trong clipboard hệ điều hành', () {
    test(
      'Copy tệp ở Explorer/Finder → trả bytes, tên tệp và mime theo đuôi',
      () async {
        // given — người dùng copy 1 ảnh và 1 tài liệu
        final photo = writeTempFile('anh-nghi-mat.JPG', [1, 2, 3]);
        final report = writeTempFile('bao-cao.docx', [4, 5]);
        mockSystemClipboard(filePaths: [photo.path, report.path]);

        // when
        final files = await ClipboardService.readClipboardFiles();

        // then
        expect(files, hasLength(2));
        expect(files[0].name, 'anh-nghi-mat.JPG');
        expect(files[0].bytes, Uint8List.fromList([1, 2, 3]));
        expect(
          files[0].mimeType,
          'image/jpeg',
          reason: 'Đuôi tệp viết hoa vẫn phải nhận ra là ảnh để preview đúng',
        );
        expect(files[1].name, 'bao-cao.docx');
        // Mime đầy đủ do AttachmentRepository suy lại lúc upload; preview chỉ cần
        // biết đây không phải ảnh.
        expect(files[1].mimeType, 'application/octet-stream');
      },
    );

    test(
      'Đường dẫn không còn tồn tại (thư mục hoặc tệp đã xoá) → bỏ qua',
      () async {
        final existing = writeTempFile('con-lai.pdf', [9]);
        mockSystemClipboard(
          filePaths: ['${tempDir.path}/da-xoa.pdf', existing.path],
        );

        final files = await ClipboardService.readClipboardFiles();

        expect(files, hasLength(1));
        expect(files.single.name, 'con-lai.pdf');
      },
    );

    test(
      'Không có tệp, chỉ có ảnh bitmap → trả 1 ảnh PNG đặt tên tự sinh',
      () async {
        mockSystemClipboard(imageBytes: Uint8List.fromList([7, 7, 7]));

        final files = await ClipboardService.readClipboardFiles();

        expect(files, hasLength(1));
        expect(files.single.mimeType, 'image/png');
        expect(files.single.name, matches(RegExp(r'^pasted_image_\d+\.png$')));
        expect(files.single.bytes, Uint8List.fromList([7, 7, 7]));
      },
      skip: _skipOnWindows,
    );

    test(
      'Copy tệp ảnh → ưu tiên tệp gốc, không lấy bản bitmap kèm theo',
      () async {
        final photo = writeTempFile('meo.png', [1]);
        mockSystemClipboard(
          filePaths: [photo.path],
          imageBytes: Uint8List.fromList([2, 2]),
        );

        final files = await ClipboardService.readClipboardFiles();

        expect(files, hasLength(1));
        expect(files.single.name, 'meo.png');
      },
    );

    test('Clipboard chỉ có text → trả danh sách rỗng', () async {
      mockSystemClipboard();

      expect(await ClipboardService.readClipboardFiles(), isEmpty);
    });

    test('Plugin clipboard chưa đăng ký → trả rỗng thay vì ném lỗi', () async {
      mockMissingPlugin();

      expect(await ClipboardService.readClipboardFiles(), isEmpty);
    });
  });

  group('readClipboardFiles — tệp copy tồn tại nhưng không đọc được', () {
    /// Tệp bị ứng dụng khác khoá, tệp chỉ-trên-mây chưa tải về hay thiếu quyền
    /// đều cho cùng một kết quả phía app: `exists()` đúng nhưng đọc thì lỗi.
    File writeUnreadableFile(String name) {
      final file = writeTempFile(name, [1, 2, 3]);
      Process.runSync('chmod', ['000', file.path]);
      return file;
    }

    test(
      'Chỉ có tệp không đọc được → trả rỗng thay vì ném lỗi làm Ctrl+V im lặng',
      () async {
        final locked = writeUnreadableFile('dang-bi-khoa.png');
        mockSystemClipboard(filePaths: [locked.path]);

        expect(await ClipboardService.readClipboardFiles(), isEmpty);
      },
      skip: _skipChmodOnWindows,
    );

    test(
      'Một tệp không đọc được, một tệp đọc được → vẫn nhận tệp đọc được',
      () async {
        final locked = writeUnreadableFile('dang-bi-khoa.png');
        final readable = writeTempFile('bao-gia.pdf', [9]);
        mockSystemClipboard(filePaths: [locked.path, readable.path]);

        final files = await ClipboardService.readClipboardFiles();

        expect(files.single.name, 'bao-gia.pdf');
      },
      skip: _skipChmodOnWindows,
    );

    test(
      'Tệp không đọc được nhưng clipboard còn bản bitmap → lùi về ảnh bitmap',
      () async {
        // given — copy một tệp ảnh đặt cả đường dẫn lẫn bitmap lên clipboard
        final locked = writeUnreadableFile('dang-bi-khoa.png');
        mockSystemClipboard(
          filePaths: [locked.path],
          imageBytes: Uint8List.fromList([7, 7, 7]),
        );

        // when
        final files = await ClipboardService.readClipboardFiles();

        // then
        expect(files.single.mimeType, 'image/png');
        expect(files.single.bytes, Uint8List.fromList([7, 7, 7]));
      },
      skip: _skipChmodOnWindows,
    );
  });
}
