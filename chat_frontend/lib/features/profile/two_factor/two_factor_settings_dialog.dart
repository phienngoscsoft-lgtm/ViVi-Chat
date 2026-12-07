import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/user_facing_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/two_factor.dart';
import '../../../data/two_factor_repository.dart';
import '../../../l10n/app_localizations.dart';
import 'two_factor_setup_flow.dart';

/// Hộp thoại "Xác thực 2 lớp" trong cài đặt tài khoản (feature 043): xem trạng
/// thái, bật (luồng thiết lập) hoặc tắt (bằng mã hiện tại / mã dự phòng).
class TwoFactorSettingsDialog extends ConsumerStatefulWidget {
  const TwoFactorSettingsDialog({super.key});

  static Future<void> show(BuildContext context) => showDialog<void>(
    context: context,
    builder: (_) => const TwoFactorSettingsDialog(),
  );

  @override
  ConsumerState<TwoFactorSettingsDialog> createState() =>
      _TwoFactorSettingsDialogState();
}

class _TwoFactorSettingsDialogState
    extends ConsumerState<TwoFactorSettingsDialog> {
  final _disableCode = TextEditingController();
  bool _settingUp = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _disableCode.dispose();
    super.dispose();
  }

  Future<void> _disable() async {
    if (_disableCode.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(twoFactorRepositoryProvider)
          .disable(_disableCode.text.trim());
      ref.invalidate(twoFactorStatusProvider);
      if (!mounted) return;
      AppToast.show(
        context,
        AppLocalizations.of(context)!.twoFactorDisabledToast,
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onSetupFinished() {
    AppToast.show(context, AppLocalizations.of(context)!.twoFactorEnabledToast);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final status = ref.watch(twoFactorStatusProvider);
    return AlertDialog(
      title: Text(l10n.twoFactorTitle),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: status.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Text(friendlyErrorMessage(e)),
            data: (value) => _settingUp
                ? TwoFactorSetupFlow(onFinished: _onSetupFinished)
                : _buildStatus(l10n, value),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }

  Widget _buildStatus(AppLocalizations l10n, TwoFactorStatus status) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.twoFactorDescription,
          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Icon(
              status.enabled ? Icons.verified_user : Icons.shield_outlined,
              color: status.enabled ? Colors.green : AppColors.textSecondary,
            ),
            const SizedBox(width: 8),
            Text(
              status.enabled ? l10n.twoFactorStatusOn : l10n.twoFactorStatusOff,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (status.enabled) ...[
              const Spacer(),
              Text(
                l10n.twoFactorRecoveryRemaining(status.recoveryCodesRemaining),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        if (!status.enabled)
          ElevatedButton(
            onPressed: () => setState(() => _settingUp = true),
            child: Text(l10n.twoFactorEnable),
          )
        else ...[
          Text(l10n.twoFactorDisableBody, style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 8),
          TextField(
            controller: _disableCode,
            decoration: InputDecoration(
              hintText: l10n.twoFactorCodeOrRecoveryHint,
              border: const OutlineInputBorder(),
              errorText: _error,
            ),
            onSubmitted: (_) => _disable(),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.unreadRed,
            ),
            onPressed: _busy ? null : _disable,
            child: Text(l10n.twoFactorDisable),
          ),
        ],
      ],
    );
  }
}
