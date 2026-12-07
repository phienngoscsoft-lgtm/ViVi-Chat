import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Feature 014 — Render tin nhắn `content_type='system'` (vd "Nhóm đã được
/// tạo", "{X} đã thêm {Y}", "{X} đã rời nhóm",...) dạng **pill centered xám**
/// giữa khung chat thay vì bubble cá nhân.
///
/// Phong cách giống [DateSeparator] (cùng tone xám-trắng) nhưng padding rộng
/// hơn để chứa text dài đa dòng. Không có avatar, không cluster, không reply,
/// không reaction — chỉ là thông báo biến cố lifecycle của hội thoại.
class SystemEventBubble extends StatelessWidget {
  const SystemEventBubble({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 24),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFEBECF0),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
