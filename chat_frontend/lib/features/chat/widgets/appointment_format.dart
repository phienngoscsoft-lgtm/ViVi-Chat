import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/appointment.dart';
import '../../../core/l10n/current_l10n.dart';

/// Định dạng hiển thị nhắc hẹn, dùng chung cho thẻ trong khung chat, danh sách
/// ở bảng "Nhắc hẹn" và hộp thoại chi tiết — ba nơi phải đọc ra cùng một chuỗi.

DateTime appointmentLocalTime(int epochMs) =>
    DateTime.fromMillisecondsSinceEpoch(epochMs).toLocal();

/// "Chủ nhật" — dùng cho đầu thẻ lịch.
String appointmentWeekdayLong(DateTime time) =>
    currentL10n().weekdayLong('${time.weekday}');

/// "05" — số ngày luôn 2 chữ số để cột lịch không nhảy bề ngang.
String appointmentDayNumber(DateTime time) =>
    time.day.toString().padLeft(2, '0');

/// "Tháng 7"
String appointmentMonthLabel(DateTime time) =>
    currentL10n().monthLabel('${time.month}');

/// "CN 05/07/2026 lúc 21:23" — dòng thời gian đầy đủ dưới tiêu đề.
String appointmentWhenLabel(int epochMs) {
  final time = appointmentLocalTime(epochMs);
  final weekday = currentL10n().weekdayShort('${time.weekday}');
  final day = appointmentDayNumber(time);
  final month = time.month.toString().padLeft(2, '0');
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return currentL10n().appointmentWhen(
    weekday,
    '$day/$month/${time.year}',
    '$hour:$minute',
  );
}

String appointmentRepeatLabel(String repeatType) {
  switch (repeatType.toLowerCase()) {
    case 'daily':
      return currentL10n().repeatDaily;
    case 'weekly':
      return currentL10n().repeatWeekly;
    case 'monthly':
      return currentL10n().repeatMonthly;
    default:
      return currentL10n().repeatNone;
  }
}

String appointmentAudienceLabel(Appointment appointment) =>
    appointment.remindAll
    ? currentL10n().remindEveryone
    : currentL10n().remindSomePeople(appointment.assigneeIds.length);

/// Nhãn + icon + màu theo kiểu lặp. Gom một chỗ để thẻ trong chat, dòng danh
/// sách và hộp thoại chi tiết cùng gọi nhắc hẹn này là "Hàng tuần" như nhau.
class AppointmentRepeatStyle {
  final String label;
  final IconData icon;
  final Color color;

  /// Có lặp hay chỉ nhắc một lần — nơi hiển thị dùng cờ này để làm nổi huy
  /// hiệu lặp và làm nhạt huy hiệu "Một lần".
  final bool isRepeating;

  const AppointmentRepeatStyle._({
    required this.label,
    required this.icon,
    required this.color,
    required this.isRepeating,
  });

  factory AppointmentRepeatStyle.of(String repeatType) {
    switch (repeatType.toLowerCase()) {
      case 'daily':
        return AppointmentRepeatStyle._(
          label: currentL10n().repeatDaily,
          icon: Icons.repeat_rounded,
          color: AppColors.brandBlue,
          isRepeating: true,
        );
      case 'weekly':
        return AppointmentRepeatStyle._(
          label: currentL10n().repeatWeekly,
          icon: Icons.repeat_rounded,
          color: AppColors.brandBlue,
          isRepeating: true,
        );
      case 'monthly':
        return AppointmentRepeatStyle._(
          label: currentL10n().repeatMonthly,
          icon: Icons.repeat_rounded,
          color: AppColors.brandBlue,
          isRepeating: true,
        );
      default:
        return AppointmentRepeatStyle._(
          label: currentL10n().repeatOnce,
          icon: Icons.repeat_one_rounded,
          color: AppColors.textSecondary,
          isRepeating: false,
        );
    }
  }
}

/// Nhãn + màu + icon theo trạng thái nhắc hẹn. Gom một chỗ để thẻ chat, dòng
/// danh sách và hộp thoại chi tiết không lệch nhau khi thêm trạng thái mới.
class AppointmentStatusStyle {
  final String label;
  final Color color;
  final IconData icon;
  final bool isActive;
  final bool isCancelled;

  const AppointmentStatusStyle._({
    required this.label,
    required this.color,
    required this.icon,
    required this.isActive,
    required this.isCancelled,
  });

  factory AppointmentStatusStyle.of(Appointment appointment) {
    switch (appointment.status) {
      case 'cancelled':
        return AppointmentStatusStyle._(
          label: currentL10n().appointmentCancelledStatus,
          color: AppColors.textSecondary,
          icon: Icons.alarm_off_rounded,
          isActive: false,
          isCancelled: true,
        );
      case 'completed':
        return AppointmentStatusStyle._(
          label: currentL10n().appointmentRemindedStatus,
          color: AppColors.onlineGreen,
          icon: Icons.alarm_on_rounded,
          isActive: false,
          isCancelled: false,
        );
      default:
        return AppointmentStatusStyle._(
          label: currentL10n().appointmentUpcomingStatus,
          color: AppColors.danger,
          icon: Icons.alarm_rounded,
          isActive: true,
          isCancelled: false,
        );
    }
  }
}
