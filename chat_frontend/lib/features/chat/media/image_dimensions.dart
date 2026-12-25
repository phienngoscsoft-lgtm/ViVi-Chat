import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Từ mốc này trở đi, chiều xoay EXIF là xoay 90°/270°: ảnh hiện ra bị đổi chỗ
/// bề ngang với chiều cao so với số ghi trong phần đầu tệp.
const int _firstSidewaysOrientation = 5;

typedef ImageDimensions = ({int width, int height});

/// Kích thước hiển thị của ảnh, chỉ đọc phần đầu tệp chứ không giải mã điểm ảnh.
///
/// Trả `null` khi không nhận ra định dạng — nơi gọi tự chọn tỉ lệ dự phòng.
ImageDimensions? readImageDimensions(Uint8List bytes) {
  try {
    final info = img.findDecoderForData(bytes)?.startDecode(bytes);
    if (info == null || info.width <= 0 || info.height <= 0) return null;
    final orientation = img.decodeJpgExif(bytes)?.imageIfd.orientation ?? 1;
    return orientation >= _firstSidewaysOrientation
        ? (width: info.height, height: info.width)
        : (width: info.width, height: info.height);
  } catch (_) {
    // Tệp hỏng hoặc cụt: bộ đọc ném đủ loại lỗi, không đáng chặn việc gửi.
    return null;
  }
}
