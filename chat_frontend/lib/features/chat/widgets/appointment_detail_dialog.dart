import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/appointment.dart';
import 'appointment_calendar_tile.dart';
import 'appointment_format.dart';
import '../../../l10n/app_localizations.dart';

/// Hành động người dùng chọn trong hộp thoại chi tiết. Hộp thoại chỉ *trả về*
/// lựa chọn — việc gọi API do màn hình chủ quản (chat hoặc bảng nhắc hẹn) làm,
/// vì mỗi nơi có cách làm mới danh sách riêng.
enum AppointmentDetailAction { edit, cancel }

/// Chi tiết một nhắc hẹn: khối lịch, tiêu đề, thời gian, lặp lại, phạm vi nhắc.
/// Người tạo còn thấy nút sửa / huỷ khi nhắc hẹn còn hiệu lực.
class AppointmentDetailDialog extends StatelessWidget {
  final Appointment appointment;
  final String myUserId;

  const AppointmentDetailDialog({
    super.key,
    required this.appointment,
    required this.myUserId,
  });

  static Future<AppointmentDetailAction?> show(
    BuildContext context, {
    required Appointment appointment,
    required String myUserId,
  }) {
    return showDialog<AppointmentDetailAction>(
      context: context,
      builder: (_) =>
          AppointmentDetailDialog(appointment: appointment, myUserId: myUserId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = AppointmentStatusStyle.of(appointment);
    final canManage = appointment.creatorId == myUserId && status.isActive;

    return Dialog(
      backgroundColor: AppColors.paneBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(context),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  AppointmentCalendarBlock(appointment: appointment),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          appointment.title,
                          style: TextStyle(
                            fontSize: 16,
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
                        _StatusBadge(status: status),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Column(
                children: [
                  _InfoRow(
                    icon: Icons.access_time_rounded,
                    text: appointmentWhenLabel(appointment.appointmentTime),
                  ),
                  _InfoRow(
                    icon: Icons.repeat_rounded,
                    text: appointmentRepeatLabel(appointment.repeatType),
                  ),
                  _InfoRow(
                    icon: Icons.people_alt_rounded,
                    text: appointmentAudienceLabel(appointment),
                  ),
                ],
              ),
            ),
            _actions(context, canManage: canManage),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
    child: Row(
      children: [
        Expanded(
          child: Text(
            AppLocalizations.of(context)!.appointmentDetails,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        IconButton(
          tooltip: AppLocalizations.of(context)!.close,
          icon: const Icon(Icons.close, size: 20),
          color: AppColors.textSecondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );

  Widget _actions(BuildContext context, {required bool canManage}) {
    if (!canManage) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: SizedBox(
          height: 40,
          child: ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.brandBlueSoft,
              foregroundColor: AppColors.brandBlue,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(AppLocalizations.of(context)!.close),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 40,
              child: OutlinedButton.icon(
                onPressed: () =>
                    Navigator.of(context).pop(AppointmentDetailAction.cancel),
                icon: const Icon(Icons.cancel_outlined, size: 16),
                label: Text(
                  AppLocalizations.of(context)!.cancelAppointmentShort,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: const BorderSide(color: AppColors.danger),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SizedBox(
              height: 40,
              child: ElevatedButton.icon(
                onPressed: () =>
                    Navigator.of(context).pop(AppointmentDetailAction.edit),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: Text(AppLocalizations.of(context)!.editLabel),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.brandBlue,
                  foregroundColor: AppColors.textInverse,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;
  const _InfoRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
          ),
        ),
      ],
    ),
  );
}

class _StatusBadge extends StatelessWidget {
  final AppointmentStatusStyle status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: status.color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(status.icon, size: 13, color: status.color),
        const SizedBox(width: 5),
        Text(
          status.label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: status.color,
          ),
        ),
      ],
    ),
  );
}
