import 'package:chat_frontend/features/chat/widgets/single_media_box.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Khung của ảnh/video gửi lẻ (kiểu Zalo): to nhất có thể, giữ tỉ lệ gốc.
void main() {
  test('Ảnh chụp màn hình máy tính → rộng hết mức cho phép', () {
    final box = singleMediaBoxSize(aspectRatio: 1.8, naturalWidth: 1824);

    expect(box.width, kSingleMediaMaxWidth);
    expect(box.aspectRatio, closeTo(1.8, 0.001));
  });

  test('Ảnh dọc → chặn theo chiều cao, giữ tỉ lệ', () {
    final box = singleMediaBoxSize(aspectRatio: 0.46, naturalWidth: 1080);

    expect(box.height, closeTo(kSingleMediaMaxHeight, 0.01));
    expect(box.aspectRatio, closeTo(0.46, 0.001));
  });

  test('Ảnh nhỏ hơn khung → không phóng quá cỡ gốc', () {
    expect(singleMediaBoxSize(aspectRatio: 1, naturalWidth: 300).width, 300);
  });

  test('Ảnh bé tí → vẫn đủ to để nhìn và bấm', () {
    expect(
      singleMediaBoxSize(aspectRatio: 1, naturalWidth: 32).width,
      kSingleMediaMinWidth,
    );
  });

  test('Thiếu kích thước gốc → dùng bề ngang tối thiểu', () {
    expect(
      singleMediaBoxSize(aspectRatio: 1, naturalWidth: null).width,
      kSingleMediaMinWidth,
    );
  });

  group('Bề ngang giải mã ảnh', () {
    const box = Size(600, 450);

    test('Chỗ vẽ rộng hơn khung → giải mã đúng bằng khung', () {
      expect(singleMediaDecodeWidth(box, maxWidth: 760), 600);
      expect(singleMediaDecodeWidth(box, maxWidth: double.infinity), 600);
    });

    test('Chỗ vẽ hẹp (điện thoại) → theo chỗ vẽ, không thấp hơn nó', () {
      expect(singleMediaDecodeWidth(box, maxWidth: 292), 300);
    });

    test('Cửa sổ đổi cỡ vài điểm → giữ nguyên, ảnh không phải giải mã lại', () {
      expect(
        singleMediaDecodeWidth(box, maxWidth: 412),
        singleMediaDecodeWidth(box, maxWidth: 487),
      );
    });

    test('Làm tròn lên không vượt quá khung', () {
      expect(singleMediaDecodeWidth(const Size(360, 480), maxWidth: 340), 360);
    });
  });
}
