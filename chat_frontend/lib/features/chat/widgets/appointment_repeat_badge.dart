import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'appointment_format.dart';

/// Huy hiệu kiểu lặp của một nhắc hẹn: "Một lần" / "Hàng ngày" / "Hàng tuần" /
/// "Hàng tháng". Đặt cạnh dòng thời gian ở thẻ trong chat và dòng trong bảng
/// "Nhắc hẹn" để nhìn là biết nhắc một lần hay lặp lại.
class AppointmentRepeatBadge extends StatelessWidget {
  final String repeatType;

  const AppointmentRepeatBadge({super.key, required this.repeatType});

  @override
  Widget build(BuildContext context) {
    final repeat = AppointmentRepeatStyle.of(repeatType);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: repeat.isRepeating
            ? repeat.color.withValues(alpha: 0.12)
            : AppColors.hover,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(repeat.icon, size: 12, color: repeat.color),
          const SizedBox(width: 4),
          Text(
            repeat.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: repeat.color,
            ),
          ),
        ],
      ),
    );
  }
}
