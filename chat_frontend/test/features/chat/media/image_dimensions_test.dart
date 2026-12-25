import 'dart:typed_data';

import 'package:chat_frontend/features/chat/media/image_dimensions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// Lưới ảnh xếp theo dáng ảnh nên phải biết kích thước ngay từ lúc chờ gửi.
void main() {
  img.Image canvas() => img.Image(width: 40, height: 30);

  test('PNG và JPEG → đúng bề ngang, chiều cao', () {
    expect(readImageDimensions(img.encodePng(canvas())), (
      width: 40,
      height: 30,
    ));
    expect(readImageDimensions(img.encodeJpg(canvas())), (
      width: 40,
      height: 30,
    ));
  });

  test('JPEG chụp dọc ghi chiều xoay trong EXIF → trả kích thước đã xoay', () {
    final sideways = canvas()..exif.imageIfd.orientation = 6;

    expect(readImageDimensions(img.encodeJpg(sideways)), (
      width: 30,
      height: 40,
    ));
  });

  test('Tệp không phải ảnh hoặc bị cụt → null, không ném lỗi', () {
    expect(readImageDimensions(Uint8List.fromList([1, 2, 3])), isNull);
    expect(readImageDimensions(Uint8List(0)), isNull);
    expect(
      readImageDimensions(
        Uint8List.sublistView(img.encodePng(canvas()), 0, 12),
      ),
      isNull,
    );
  });
}
