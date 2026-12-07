import 'package:chat_frontend/features/chat/media/image_send_preparation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// Ảnh chọn từ thư viện trước đây bị ép sang JPEG để né HEIC của iPhone, khiến
/// GIF mất chuyển động. Test này khoá lại ngoại lệ dành cho GIF.
///
/// Nhánh transcode chỉ kiểm được trên nền tảng dùng bộ nén thuần Dart
/// (Windows/Linux); bộ nén native của android/ios/macos không chạy trong unit
/// test.
void main() {
  final gifBytes = Uint8List.fromList('GIF89a...noi-dung'.codeUnits);

  group('Ảnh động giữ nguyên bytes gốc', () {
    test('File .gif → không transcode, mime là image/gif', () async {
      final file = XFile.fromData(
        gifBytes,
        name: 'anh-vui.gif',
        path: 'anh-vui.gif',
        mimeType: 'image/gif',
      );

      final prepared = await prepareImageForSend(file);

      expect(prepared.bytes, gifBytes);
      expect(prepared.mimeType, 'image/gif');
      expect(
        prepared.name,
        endsWith('.gif'),
        reason: 'đuôi phải khớp nội dung để người nhận tải về mở đúng',
      );
    });

    test('Thư viện ảnh không khai mime → nhận ra GIF qua đuôi file', () async {
      final file = XFile.fromData(
        gifBytes,
        name: 'IMG_0001.GIF',
        path: 'IMG_0001.GIF',
      );

      final prepared = await prepareImageForSend(file);

      expect(prepared.bytes, gifBytes);
      expect(prepared.mimeType, 'image/gif');
    });
  });

  group('Windows — không có bộ nén native', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.windows);
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test(
      'Ảnh PNG → transcode được sang JPEG, không ném UnimplementedError',
      () async {
        final pngFile = _pngFile(width: 40, height: 30, name: 'anh-chup.png');

        final prepared = await prepareImageForSend(pngFile);

        expect(prepared.mimeType, 'image/jpeg');
        expect(prepared.name, endsWith('.jpg'));
        expect(
          prepared.bytes.sublist(0, 2),
          [0xFF, 0xD8],
          reason: 'bytes phải là JPEG thật (magic SOI) chứ không phải PNG gốc',
        );
      },
    );

    test('Ảnh vượt 1600px → thu nhỏ cạnh dài về 1600, giữ tỉ lệ', () async {
      final pngFile = _pngFile(width: 2400, height: 1200, name: 'to-bu.png');

      final prepared = await prepareImageForSend(pngFile);

      final decoded = img.decodeJpg(prepared.bytes)!;
      expect(decoded.width, 1600);
      expect(decoded.height, 800);
    });

    test('File không giải mã được → giữ nguyên bytes và mime gốc', () async {
      final rubbish = Uint8List.fromList('day khong phai anh'.codeUnits);
      final file = XFile.fromData(
        rubbish,
        name: 'hong.png',
        path: 'hong.png',
        mimeType: 'image/png',
      );

      final prepared = await prepareImageForSend(file);

      expect(prepared.bytes, rubbish);
      expect(prepared.mimeType, 'image/png');
      expect(prepared.name, 'hong.png');
    });
  });
}

/// Sinh một file PNG thật để đi qua đúng đường giải mã của bộ nén thuần Dart.
XFile _pngFile({
  required int width,
  required int height,
  required String name,
}) {
  final canvas = img.Image(width: width, height: height);
  img.fill(canvas, color: img.ColorRgb8(20, 120, 200));
  return XFile.fromData(
    img.encodePng(canvas),
    name: name,
    path: name,
    mimeType: 'image/png',
  );
}
