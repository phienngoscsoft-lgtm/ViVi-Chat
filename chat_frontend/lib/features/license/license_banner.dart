import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/license_status.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'license_state.dart';

/// Người dùng đã tự đóng banner "sắp hết hạn" trong phiên này.
/// Chỉ áp dụng cho cảnh báo sớm — banner hết hạn không cho đóng.
final _warningDismissedProvider = StateProvider<bool>((ref) => false);

/// Dải cảnh báo bản quyền hiển thị trên cùng mọi màn hình trong app.
class LicenseBanner extends ConsumerWidget {
  const LicenseBanner({super.key});

  static const Color _warningBg = Color(0xFFFFF4E5);
  static const Color _warningFg = Color(0xFF8A5300);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final status = ref
        .watch(licenseStatusProvider)
        .maybeWhen(data: (value) => value, orElse: () => LicenseStatus.none);

    if (!status.needsAttention) return const SizedBox.shrink();

    final isGrace = status.state == LicenseState.grace;
    if (!isGrace && ref.watch(_warningDismissedProvider)) {
      return const SizedBox.shrink();
    }

    return Material(
      color: isGrace ? AppColors.danger : _warningBg,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          child: Row(
            children: [
              Icon(
                isGrace ? Icons.error_outline : Icons.warning_amber_rounded,
                size: 20,
                color: isGrace ? AppColors.textInverse : _warningFg,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _message(context, status),
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    fontWeight: isGrace ? FontWeight.w600 : FontWeight.w500,
                    color: isGrace ? AppColors.textInverse : _warningFg,
                  ),
                ),
              ),
              if (!isGrace)
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  color: _warningFg,
                  tooltip: l10n.hideNotification,
                  onPressed: () =>
                      ref.read(_warningDismissedProvider.notifier).state = true,
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _message(BuildContext context, LicenseStatus status) {
    final l10n = AppLocalizations.of(context)!;
    if (status.state == LicenseState.grace) {
      final days = status.daysUntilShutdown;
      final deadline = days <= 0
          ? l10n.licenseWithinToday
          : l10n.timeDaysAgo(days);
      return l10n.licenseExpiredAlert(deadline);
    }

    final days = status.daysUntilExpiry;
    final remaining = days <= 0
        ? l10n.licenseWithinToday
        : l10n.timeDaysAgo(days);
    return l10n.licenseWillExpireAlert(remaining);
  }
}
