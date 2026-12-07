import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/models/shared_item.dart';
import 'package:chat_frontend/features/chat/info/widgets/media_thumb_image.dart';

const _cellSide = 100.0;
const _devicePixelRatio = 2.0;

/// Ô 100px × DPR 2 = 200px thật, làm tròn lên bội 128.
const _expectedDecodePx = 256;

MediaItem _photo({
  int? width,
  int? height,
  String url = 'http://localhost:9000/chat-attachments/img/a.jpg?sig=first',
}) => MediaItem(
  messageId: 'msg_photo_1',
  senderId: 'user_1',
  contentType: 'image',
  url: url,
  width: width,
  height: height,
  createdAt: DateTime(2026, 9, 27),
);

Widget _cell(MediaItem item) => MediaQuery(
  data: const MediaQueryData(devicePixelRatio: _devicePixelRatio),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: SizedBox.square(
        dimension: _cellSide,
        child: MediaThumbImage(item: item, errorWidget: const SizedBox()),
      ),
    ),
  ),
);

CachedNetworkImage _renderedImage(WidgetTester tester) =>
    tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));

void main() {
  group('MediaThumbImage — giải mã theo cỡ ô', () {
    testWidgets('Ảnh ngang → chỉ đặt chiều cao giải mã, bề ngang theo tỉ lệ', (
      tester,
    ) async {
      await tester.pumpWidget(_cell(_photo(width: 4000, height: 3000)));

      final image = _renderedImage(tester);
      expect(image.memCacheHeight, _expectedDecodePx);
      expect(
        image.memCacheWidth,
        isNull,
        reason: 'đặt cả hai chiều thì ảnh bị ép vuông — méo hình',
      );
    });

    testWidgets('Ảnh dọc → chỉ đặt bề ngang giải mã', (tester) async {
      await tester.pumpWidget(_cell(_photo(width: 3000, height: 4000)));

      final image = _renderedImage(tester);
      expect(image.memCacheWidth, _expectedDecodePx);
      expect(image.memCacheHeight, isNull);
    });

    testWidgets('Tin cũ thiếu kích thước gốc → giải mã theo bề ngang', (
      tester,
    ) async {
      await tester.pumpWidget(_cell(_photo()));

      final image = _renderedImage(tester);
      expect(image.memCacheWidth, _expectedDecodePx);
      expect(image.memCacheHeight, isNull);
    });

    test('Cỡ giải mã làm tròn lên bội 128 để kéo giãn cửa sổ không giải mã lại '
        'từng khung hình', () {
      expect(
        MediaThumbImage.decodeSizeFor(BoxConstraints.tight(Size(100, 100)), 1),
        128,
      );
      expect(
        MediaThumbImage.decodeSizeFor(BoxConstraints.tight(Size(110, 110)), 1),
        128,
        reason: 'đổi cỡ ô trong cùng một bậc giữ nguyên cỡ giải mã',
      );
      expect(
        MediaThumbImage.decodeSizeFor(BoxConstraints.tight(Size(70, 70)), 3),
        256,
      );
    });

    test('Ô chưa có cỡ (0px) vẫn trả cỡ giải mã dương', () {
      expect(
        MediaThumbImage.decodeSizeFor(BoxConstraints.tight(Size.zero), 2),
        128,
      );
    });
  });

  group('MediaThumbImage — khoá cache ổn định khi URL ký lại', () {
    testWidgets('Khoá cache là messageId, không phải URL presigned', (
      tester,
    ) async {
      await tester.pumpWidget(_cell(_photo()));

      expect(_renderedImage(tester).cacheKey, 'msg_photo_1');
    });

    testWidgets(
      'URL ký lại → dựng lại ô (ô lỗi vì link hết hạn được tải lại) nhưng '
      'giữ nguyên khoá cache',
      (tester) async {
        await tester.pumpWidget(_cell(_photo()));
        final before = _renderedImage(tester);

        await tester.pumpWidget(
          _cell(
            _photo(
              url:
                  'http://localhost:9000/chat-attachments/img/a.jpg?sig=second',
            ),
          ),
        );
        final after = _renderedImage(tester);

        expect(after.key, isNot(before.key));
        expect(after.cacheKey, before.cacheKey);
      },
    );
  });
}
