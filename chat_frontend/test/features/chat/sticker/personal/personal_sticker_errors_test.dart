import 'package:chat_frontend/core/l10n/current_l10n.dart';
import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/features/chat/sticker/personal/personal_sticker_errors.dart';
import 'package:chat_frontend/features/chat/sticker/personal/sticker_image_preparation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature 039 — mỗi loại file không hợp lệ có câu báo riêng, nói rõ nguyên nhân
/// và việc cần làm (FR-012).
void main() {
  setUp(() => setCurrentLanguage('vi'));

  test('Ảnh GIF → báo sticker chỉ dùng ảnh tĩnh', () {
    expect(
      personalStickerErrorMessage(const StickerSourceGifException()),
      'Sticker chỉ dùng ảnh tĩnh nên chưa nhận ảnh GIF. '
      'Hãy chọn ảnh JPG, PNG hoặc WebP.',
    );
  });

  test('Định dạng thiết bị không đọc được → gợi ý JPG, PNG, WebP', () {
    expect(
      personalStickerErrorMessage(
        const StickerSourceUnsupportedFormatException(),
      ),
      'Định dạng này chưa dùng được để làm sticker. '
      'Hãy chọn ảnh JPG, PNG hoặc WebP.',
    );
  });

  test('Ảnh hỏng → gợi ý thử ảnh khác', () {
    expect(
      personalStickerErrorMessage(const StickerSourceUnreadableException()),
      'Ảnh bị lỗi nên không đọc được. Hãy thử ảnh khác.',
    );
  });

  test('Ảnh vượt 100 megapixel → báo ảnh quá lớn', () {
    expect(
      personalStickerErrorMessage(const StickerSourceTooLargeException()),
      'Ảnh quá lớn, hãy chọn ảnh nhỏ hơn',
    );
  });

  test('Máy chủ từ chối định dạng → cùng câu báo với phía ứng dụng', () {
    expect(
      personalStickerErrorMessage(
        ApiException(400, 'STICKER_UNSUPPORTED_FORMAT', 'x'),
      ),
      personalStickerErrorMessage(
        const StickerSourceUnsupportedFormatException(),
      ),
    );
  });
}
