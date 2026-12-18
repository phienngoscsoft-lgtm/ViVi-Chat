import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/l10n/current_l10n.dart';

/// Pill xám phân tách các cụm tin nhắn theo ngày (Hôm nay / Hôm qua / dd/MM/yyyy).
/// Cách Zalo gom theo "biên ngày" thay vì cố định mỗi N tin một mốc.
class DateSeparator extends StatelessWidget {
  const DateSeparator({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            // Xám ấm hợp với nền chat #F3F2F0 (nhãn ngày của Viber).
            color: const Color(0xFFBAB8BB),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textInverse,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

/// Quy ước Zalo: "Hôm nay" / "Hôm qua" / "dd/MM/yyyy" cho các ngày khác.
String formatDateSeparator(DateTime ts, {DateTime? now}) {
  final today = _stripTime(now ?? DateTime.now());
  final date = _stripTime(ts);
  final diff = today.difference(date).inDays;
  if (diff == 0) return currentL10n().today;
  if (diff == 1) return currentL10n().yesterday;
  final dd = date.day.toString().padLeft(2, '0');
  final mm = date.month.toString().padLeft(2, '0');
  return '$dd/$mm/${date.year}';
}

DateTime _stripTime(DateTime dt) => DateTime(dt.year, dt.month, dt.day);
