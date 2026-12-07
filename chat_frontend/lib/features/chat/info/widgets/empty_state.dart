import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Empty state văn xuôi dùng trong các section Media / File / Link
/// khi conversation chưa có item nào. UX Zalo: không hiện lưới rỗng mà
/// thay bằng dòng giải thích.
class InfoSectionEmpty extends StatelessWidget {
  const InfoSectionEmpty({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
      ),
    );
  }
}
