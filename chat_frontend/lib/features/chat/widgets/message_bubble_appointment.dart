import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/appointment.dart';
import 'appointment_format.dart';
import 'appointment_repeat_badge.dart';
import '../../../l10n/app_localizations.dart';

/// Thẻ nhắc hẹn nằm giữa khung chat: chuông báo, tiêu đề, thời gian và một nút
/// "Xem chi tiết". Mọi thao tác sửa / huỷ nằm trong hộp thoại chi tiết để thẻ
/// trong dòng hội thoại giữ được sự gọn gàng.
class MessageBubbleAppointment extends StatelessWidget {
  final Appointment appointment;
  final VoidCallback? onViewDetail;

  const MessageBubbleAppointment({
    super.key,
    required this.appointment,
    this.onViewDetail,
  });

  static const double _maxWidth = 320;

  @override
  Widget build(BuildContext context) {
    final status = AppointmentStatusStyle.of(appointment);

    return Container(
      constraints: const BoxConstraints(maxWidth: _maxWidth),
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.paneBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(status.icon, size: 30, color: status.color),
          const SizedBox(height: 10),
          Text(
            appointment.title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: status.isCancelled
                  ? AppColors.textSecondary
                  : AppColors.textPrimary,
              decoration: status.isCancelled
                  ? TextDecoration.lineThrough
                  : null,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.access_time_rounded,
                size: 14,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  appointmentWhenLabel(appointment.appointmentTime),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Center(
            child: AppointmentRepeatBadge(repeatType: appointment.repeatType),
          ),
          if (!status.isActive) ...[
            const SizedBox(height: 8),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: status.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  status.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: status.color,
                  ),
                ),
              ),
            ),
          ],
          if (onViewDetail != null) ...[
            const SizedBox(height: 14),
            SizedBox(
              height: 38,
              child: OutlinedButton(
                onPressed: onViewDetail,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.brandBlue,
                  side: const BorderSide(color: AppColors.brandBlue),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: Text(
                  AppLocalizations.of(context)!.pollViewDetails,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
