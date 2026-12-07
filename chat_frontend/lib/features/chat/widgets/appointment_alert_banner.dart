import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../state/appointment_alerts_state.dart';
import '../../../l10n/app_localizations.dart';

/// Dải cảnh báo nhắc hẹn tới giờ, đứng đầu khung chat cho tới khi người dùng
/// bấm "Đã xem".
///
/// Cố ý KHÔNG tự ẩn sau vài giây: nhắc hẹn là việc người dùng chủ động đặt, mà
/// pill trong dòng tin thì trôi mất cùng các tin sau — rời máy đúng lúc đó là lỡ.
class AppointmentAlertBanner extends ConsumerWidget {
  /// Hội thoại đang mở — roomId với nhóm, userId người còn lại với DM.
  final String chatId;

  const AppointmentAlertBanner({super.key, required this.chatId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref
        .watch(appointmentAlertsProvider)
        .where((alert) => alert.chatId == chatId)
        .toList(growable: false);
    if (alerts.isEmpty) return const SizedBox.shrink();

    // Nhiều nhắc hẹn cùng lúc thì hiện cái mới nhất; số còn lại gộp vào nhãn để
    // dải không đẩy khung tin nhắn xuống quá sâu.
    final latest = alerts.first;
    final olderCount = alerts.length - 1;

    return Material(
      color: AppColors.danger.withValues(alpha: 0.08),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Row(
              children: [
                const Icon(
                  Icons.alarm_rounded,
                  size: 22,
                  color: AppColors.danger,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        olderCount > 0
                            ? AppLocalizations.of(
                                context,
                              )!.appointmentWithOlder(olderCount)
                            : AppLocalizations.of(context)!.appointment,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.danger,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        latest.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => ref
                      .read(appointmentAlertsProvider.notifier)
                      .dismiss(latest.appointmentId),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    AppLocalizations.of(context)!.seenAction,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.divider),
        ],
      ),
    );
  }
}
