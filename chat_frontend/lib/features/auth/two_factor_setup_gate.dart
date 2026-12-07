import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_toast.dart';
import '../../data/auth_repository.dart';
import '../../data/two_factor_repository.dart';
import '../../l10n/app_localizations.dart';
import '../profile/two_factor/two_factor_setup_flow.dart';

/// Che app bằng màn thiết lập 2FA khi công ty bắt buộc mà người này chưa bật
/// (feature 043, `APP_TWO_FACTOR_ENFORCEMENT`). Chốt chặn thật là
/// `TwoFactorEnrollmentFilter` ở backend; đây chỉ để người dùng không loay hoay
/// với một giao diện mà thao tác nào cũng lỗi.
///
/// Không lấy được trạng thái (mất mạng, máy chủ cũ chưa có API) → cho qua: chặn
/// nhầm cả app vì một lần lỗi mạng tệ hơn để backend tự chặn.
class TwoFactorSetupGate extends ConsumerWidget {
  const TwoFactorSetupGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final setupRequired =
        ref.watch(twoFactorStatusProvider).valueOrNull?.setupRequired ?? false;
    if (!setupRequired) return child;
    return const _ForcedTwoFactorSetupScreen();
  }
}

class _ForcedTwoFactorSetupScreen extends ConsumerWidget {
  const _ForcedTwoFactorSetupScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.paneAltBg,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.divider),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    size: 40,
                    color: AppColors.brandBlue,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.twoFactorForcedTitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.twoFactorForcedBody,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  TwoFactorSetupFlow(
                    onFinished: () {
                      AppToast.show(context, l10n.twoFactorEnabledToast);
                      ref.invalidate(twoFactorStatusProvider);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => ref.read(authRepositoryProvider).logout(),
                    child: Text(l10n.logout),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
