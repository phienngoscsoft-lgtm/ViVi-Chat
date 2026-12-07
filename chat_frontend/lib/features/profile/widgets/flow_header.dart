import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Thanh tiêu đề của các hộp thoại hồ sơ (Thông tin tài khoản, đổi avatar,
/// đổi ảnh bìa, cắt ảnh): nút quay lại tuỳ chọn + tiêu đề + nút đóng.
class AvatarFlowHeader extends StatelessWidget {
  const AvatarFlowHeader({
    super.key,
    required this.title,
    required this.onClose,
    this.onBack,
  });

  final String title;
  final VoidCallback onClose;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.divider, width: 1)),
      ),
      child: Row(
        children: [
          if (onBack != null) ...[
            IconButton(
              icon: const Icon(Icons.arrow_back, size: 22),
              onPressed: onBack,
              splashRadius: 20,
            ),
            const SizedBox(width: 4),
          ] else
            const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 22),
            onPressed: onClose,
            splashRadius: 20,
          ),
        ],
      ),
    );
  }
}
