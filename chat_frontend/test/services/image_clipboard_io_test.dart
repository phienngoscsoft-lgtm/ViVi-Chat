@TestOn('vm')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:chat_frontend/services/image_clipboard.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Đặt ảnh lên clipboard hệ điều hành ở nhánh native.
///
/// Chỉ kiểm phần Dart: gọi đúng plugin, và không gọi khi không có gì để copy
/// hoặc nền tảng không hỗ trợ. Việc bytes có thật sự nằm trên clipboard hay
/// không do plugin `pasteboard` lo, phải smoke tay từng hệ điều hành.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pasteboardChannel = MethodChannel('pasteboard');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  final writtenImages = <Uint8List>[];

  /// Giả lập plugin clipboard của hệ điều hành, ghi lại ảnh nhận được.
  /// [fails] mô phỏng hệ điều hành từ chối (clipboard đang bị app khác giữ).
  void mockPasteboard({bool fails = false}) {
    messenger.setMockMethodCallHandler(pasteboardChannel, (call) async {
      if (call.method != 'writeImage') return null;
      if (fails) {
        throw PlatformException(code: '0', message: 'clipboard bận');
      }
      // Windows gửi đường dẫn tệp tạm thay vì bytes (xem plugin) — nhánh đó
      // cần smoke tay nên ở đây chỉ ghi lại khi nhận được bytes.
      if (call.arguments is Uint8List) {
        writtenImages.add(call.arguments as Uint8List);
      }
      return null;
    });
  }

  setUp(writtenImages.clear);
  tearDown(() => messenger.setMockMethodCallHandler(pasteboardChannel, null));

  final pngBytes = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);

  test('Nền tảng hỗ trợ khớp với khả năng thật của plugin pasteboard', () {
    // Linux là nền tảng duy nhất plugin không cài đặt writeImage.
    expect(supportsImageClipboard, isNot(Platform.isLinux));
  });

  test(
    'Ảnh hợp lệ → đẩy đúng bytes sang plugin và báo thành công',
    () async {
      mockPasteboard();

      final copied = await copyImageToClipboard(pngBytes, mime: 'image/png');

      expect(copied, isTrue);
      if (!Platform.isWindows) {
        expect(writtenImages.single, pngBytes);
      }
    },
    skip: supportsImageClipboard ? null : 'Nền tảng không ghi được ảnh',
  );

  test('Bytes rỗng → trả false, không đụng tới clipboard', () async {
    mockPasteboard();

    final copied = await copyImageToClipboard(Uint8List(0), mime: 'image/png');

    expect(copied, isFalse);
    expect(writtenImages, isEmpty);
  });

  test(
    'Hệ điều hành từ chối → trả false thay vì ném lỗi lên UI',
    () async {
      mockPasteboard(fails: true);

      final copied = await copyImageToClipboard(pngBytes, mime: 'image/png');

      expect(copied, isFalse);
    },
    skip: supportsImageClipboard ? null : 'Nền tảng không ghi được ảnh',
  );
}
