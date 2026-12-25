import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Dấu "đã ghim" / "đã đánh dấu" của một tin. Dùng chung cho dòng giờ của bong
/// bóng và từng ô trong cụm ảnh để hai nơi luôn cùng một ký hiệu.
class MessageMarkIcons extends StatelessWidget {
  const MessageMarkIcons({
    super.key,
    required this.isPinned,
    required this.isBookmarked,
    this.pinColor = AppColors.brandBlue,
  });

  static const double _iconSize = 11;
  static const Color _bookmarkColor = Color(0xFFF5B100);

  final bool isPinned;
  final bool isBookmarked;

  /// Bong bóng nền đặc cùng màu thương hiệu thì dấu ghim phải đổi sang màu chữ.
  final Color pinColor;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 2,
    children: [
      if (isPinned) Icon(Icons.push_pin, size: _iconSize, color: pinColor),
      if (isBookmarked)
        const Icon(Icons.star, size: _iconSize, color: _bookmarkColor),
    ],
  );
}
