import 'dart:ui';

import 'package:chat_frontend/features/chat/sticker/personal/sticker_crop_rect.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature 039 — toán khung cắt sticker: luôn trong ảnh, tỉ lệ ≤ 4:1 (FR-006).
void main() {
  const photo = Size(1200, 900);

  double ratioOf(StickerCropRect rect) => (rect.width > rect.height
      ? rect.width / rect.height
      : rect.height / rect.width);

  group('initialFor — khung mặc định', () {
    test('Ảnh thường 1200×900 → lấy trọn ảnh', () {
      final rect = StickerCropRect.initialFor(photo);

      expect(
        rect,
        const StickerCropRect(left: 0, top: 0, width: 1200, height: 900),
      );
    });

    test(
      'Ảnh chụp màn hình cuộn 1080×8000 → đoạn giữa 1080×4320 (đúng 4:1)',
      () {
        final rect = StickerCropRect.initialFor(const Size(1080, 8000));

        expect(rect.width, 1080);
        expect(rect.height, 4320);
        expect(rect.top, (8000 - 4320) / 2, reason: 'căn giữa theo chiều dọc');
      },
    );

    test('Ảnh băng ngang 5000×500 → 2000×500 ở giữa', () {
      final rect = StickerCropRect.initialFor(const Size(5000, 500));

      expect(rect.width, 2000);
      expect(rect.left, 1500);
    });
  });

  group('moveBy — kéo cả khung', () {
    test('Kéo quá mép ảnh → kẹp sát mép, không trôi ra ngoài', () {
      const rect = StickerCropRect(
        left: 100,
        top: 100,
        width: 400,
        height: 400,
      );

      final moved = rect.moveBy(const Offset(5000, -5000), photo);

      expect(moved.left, 800, reason: '1200 - 400');
      expect(moved.top, 0);
      expect(moved.width, 400, reason: 'kéo không đổi kích thước');
    });
  });

  group('resizeCorner — kéo góc', () {
    test(
      'Kéo góc dưới-phải ra ngoài ảnh → kẹp trong ảnh, góc trên-trái đứng yên',
      () {
        const rect = StickerCropRect(
          left: 100,
          top: 100,
          width: 400,
          height: 400,
        );

        final resized = rect.resizeCorner(
          StickerCropCorner.bottomRight,
          const Offset(5000, 5000),
          photo,
        );

        expect(resized.left, 100);
        expect(resized.top, 100);
        expect(resized.toRect().right, lessThanOrEqualTo(1200));
        expect(resized.toRect().bottom, lessThanOrEqualTo(900));
        expect(
          ratioOf(resized),
          lessThanOrEqualTo(StickerCropRect.maxAspectRatio),
        );
      },
    );

    test('Kéo dẹt quá 4:1 → khung bị ép về đúng 4:1', () {
      const rect = StickerCropRect(left: 0, top: 0, width: 400, height: 400);

      final resized = rect.resizeCorner(
        StickerCropCorner.bottomRight,
        const Offset(800, -300),
        photo,
      );

      expect(resized.height, 100);
      expect(resized.width, 400, reason: 'cạnh dài bị cắt về 4 × 100');
    });

    test(
      'Kéo góc trên-trái vào trong quá sâu → giữ cạnh tối thiểu, neo góc dưới-phải',
      () {
        const rect = StickerCropRect(
          left: 100,
          top: 100,
          width: 400,
          height: 400,
        );

        final resized = rect.resizeCorner(
          StickerCropCorner.topLeft,
          const Offset(1000, 1000),
          photo,
        );

        expect(resized.width, StickerCropRect.minSide);
        expect(resized.height, StickerCropRect.minSide);
        expect(
          resized.toRect().right,
          500,
          reason: 'góc dưới-phải là điểm neo',
        );
        expect(resized.toRect().bottom, 500);
      },
    );

    test(
      'Ảnh nhỏ hơn cạnh tối thiểu (20×20) → khung bằng cả ảnh, không tràn',
      () {
        final rect = StickerCropRect.initialFor(const Size(20, 20));

        final resized = rect.resizeCorner(
          StickerCropCorner.topLeft,
          const Offset(5, 5),
          const Size(20, 20),
        );

        expect(resized.left, greaterThanOrEqualTo(0));
        expect(resized.toRect().right, lessThanOrEqualTo(20));
        expect(resized.width, 20);
      },
    );
  });
}
