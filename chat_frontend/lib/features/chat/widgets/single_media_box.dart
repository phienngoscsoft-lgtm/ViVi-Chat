import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Khung lớn nhất của một ảnh/video gửi lẻ. Màn hẹp hơn thì khung co theo bong
/// bóng, vẫn giữ tỉ lệ.
const double kSingleMediaMaxWidth = 600;
const double kSingleMediaMaxHeight = 480;

/// Ảnh nhỏ (icon, ảnh cắt vội) vẫn được vẽ tối thiểu chừng này để còn nhìn và
/// bấm được; cũng là bề ngang khi không biết kích thước gốc.
const double kSingleMediaMinWidth = 240;

/// Khung vẽ một ảnh/video gửi lẻ, kiểu Zalo: càng to càng tốt trong giới hạn
/// trên, giữ đúng tỉ lệ, và không phóng quá bề ngang gốc [naturalWidth] (px) —
/// phóng nữa chỉ làm ảnh vỡ.
Size singleMediaBoxSize({
  required double aspectRatio,
  required int? naturalWidth,
}) {
  final preferredWidth = (naturalWidth ?? kSingleMediaMinWidth)
      .clamp(kSingleMediaMinWidth, kSingleMediaMaxWidth)
      .toDouble();
  final width = math.min(preferredWidth, kSingleMediaMaxHeight * aspectRatio);
  return Size(width, width / aspectRatio);
}

/// Bậc làm tròn của [singleMediaDecodeWidth].
const double _decodeWidthStep = 100;

/// Bề ngang (điểm logic) cần giải mã cho ảnh có khung [box] khi chỗ vẽ chỉ rộng
/// [maxWidth]. Điện thoại hẹp hơn khung tối đa nhiều: giải mã theo [box] thì mỗi
/// ảnh tốn gấp mấy lần bộ nhớ cần thiết.
///
/// Làm tròn LÊN theo bậc để kéo giãn cửa sổ máy tính không bắt ảnh giải mã lại
/// (và chớp) theo từng điểm ảnh.
double singleMediaDecodeWidth(Size box, {required double maxWidth}) {
  if (maxWidth >= box.width) return box.width;
  final roundedUp = (maxWidth / _decodeWidthStep).ceil() * _decodeWidthStep;
  return math.min(box.width, roundedUp);
}
