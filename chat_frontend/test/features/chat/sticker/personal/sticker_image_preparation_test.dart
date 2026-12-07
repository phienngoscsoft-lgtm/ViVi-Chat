import 'dart:typed_data';

import 'package:chat_frontend/features/chat/sticker/personal/sticker_image_preparation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// Feature 039 — xuất sticker phía ứng dụng: cắt, thu về ≤ 512px, PNG khi trong
/// suốt, JPEG khi không (FR-008, FR-009).
void main() {
  /// Ảnh RGBA thô [width]×[height]; [transparentCorner] làm điểm (0,0) trong suốt.
  Uint8List rgbaImage(int width, int height, {bool transparentCorner = false}) {
    final bytes = Uint8List(width * height * 4);
    for (var i = 0; i < width * height; i++) {
      bytes[i * 4] = 200; // R
      bytes[i * 4 + 1] = 80; // G
      bytes[i * 4 + 2] = 40; // B
      bytes[i * 4 + 3] = 255; // A — đục
    }
    if (transparentCorner) bytes[3] = 0;
    return bytes;
  }

  StickerEncodeRequest request(
    Uint8List rgba,
    int width,
    int height, {
    int left = 0,
    int top = 0,
    int? cropWidth,
    int? cropHeight,
  }) => StickerEncodeRequest(
    rgba: rgba,
    sourceWidth: width,
    sourceHeight: height,
    cropLeft: left,
    cropTop: top,
    cropWidth: cropWidth ?? width,
    cropHeight: cropHeight ?? height,
  );

  test('Ảnh đục 1600×800 → JPEG, cạnh dài 512 giữ tỉ lệ 512×256', () {
    final prepared = buildStickerBytes(
      request(rgbaImage(1600, 800), 1600, 800),
    );

    expect(prepared.mimeType, 'image/jpeg');
    expect(prepared.fileName, 'sticker.jpg');
    final decoded = img.decodeJpg(prepared.bytes)!;
    expect(decoded.width, 512);
    expect(decoded.height, 256);
  });

  test('Có điểm ảnh trong suốt → PNG, độ trong suốt được giữ', () {
    final prepared = buildStickerBytes(
      request(rgbaImage(300, 300, transparentCorner: true), 300, 300),
    );

    expect(prepared.mimeType, 'image/png');
    final decoded = img.decodePng(prepared.bytes)!;
    expect(decoded.getPixel(0, 0).a, 0);
    expect(decoded.getPixel(150, 150).a, 255);
  });

  test('Ảnh nhỏ 200×100 → giữ nguyên, không phóng to', () {
    final prepared = buildStickerBytes(request(rgbaImage(200, 100), 200, 100));

    final decoded = img.decodeJpg(prepared.bytes)!;
    expect(decoded.width, 200);
    expect(decoded.height, 100);
  });

  test('Chỉ lấy đúng vùng cắt: cắt 400×100 từ ảnh 1000×1000 → 400×100', () {
    final prepared = buildStickerBytes(
      request(
        rgbaImage(1000, 1000),
        1000,
        1000,
        left: 300,
        top: 450,
        cropWidth: 400,
        cropHeight: 100,
      ),
    );

    final decoded = img.decodeJpg(prepared.bytes)!;
    expect(decoded.width, 400);
    expect(decoded.height, 100);
  });

  test('Ảnh dọc cao 600×1800 → chiều cao 512', () {
    final prepared = buildStickerBytes(
      request(rgbaImage(600, 1800), 600, 1800),
    );

    final decoded = img.decodeJpg(prepared.bytes)!;
    expect(decoded.height, 512);
    expect(decoded.width, closeTo(171, 1));
  });

  /// Mỗi loại file không hợp lệ ra một ngoại lệ riêng để câu báo nói đúng nguyên
  /// nhân và việc cần làm (FR-012).
  group('decodeStickerSource — phân loại ảnh nguồn', () {
    Uint8List pngBytes() => img.encodePng(img.Image(width: 8, height: 8));

    Uint8List animatedPngBytes() {
      final animation = img.Image(width: 8, height: 8)
        ..addFrame(img.Image(width: 8, height: 8));
      return img.encodePng(animation);
    }

    test('PNG tĩnh hợp lệ → giải mã được, không đánh dấu ảnh động', () async {
      final source = await decodeStickerSource(pngBytes());
      addTearDown(source.dispose);

      expect(source.preview.width, 8);
      expect(source.isAnimated, isFalse);
    });

    test(
      'PNG động → vẫn nhận, đánh dấu ảnh động để bước cắt báo trước',
      () async {
        final source = await decodeStickerSource(animatedPngBytes());
        addTearDown(source.dispose);

        expect(source.isAnimated, isTrue);
      },
    );

    test('Nội dung là GIF → từ chối với lỗi GIF', () {
      final gifBytes = img.encodeGif(img.Image(width: 8, height: 8));

      expect(
        decodeStickerSource(gifBytes),
        throwsA(isA<StickerSourceGifException>()),
      );
    });

    test('Tên file .gif nhưng nội dung đã bị bộ chọn Android mã hoá lại thành '
        'PNG → vẫn từ chối với lỗi GIF', () {
      expect(
        decodeStickerSource(pngBytes(), fileName: 'scaled_meo.GIF'),
        throwsA(isA<StickerSourceGifException>()),
      );
    });

    test('File không phải ảnh (văn bản) → lỗi định dạng không hỗ trợ', () {
      final textBytes = Uint8List.fromList('ghi chú, không phải ảnh'.codeUnits);

      expect(
        decodeStickerSource(textBytes),
        throwsA(isA<StickerSourceUnsupportedFormatException>()),
      );
    });

    test('File rỗng → lỗi định dạng không hỗ trợ', () {
      expect(
        decodeStickerSource(Uint8List(0)),
        throwsA(isA<StickerSourceUnsupportedFormatException>()),
      );
    });

    test('PNG bị cắt cụt (đúng chữ ký, nội dung hỏng) → lỗi ảnh hỏng', () {
      final truncatedPng = Uint8List.sublistView(pngBytes(), 0, 12);

      expect(
        decodeStickerSource(truncatedPng),
        throwsA(isA<StickerSourceUnreadableException>()),
      );
    });
  });
}
