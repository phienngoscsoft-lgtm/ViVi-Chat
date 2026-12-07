import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/errors/user_facing_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/two_factor.dart';
import '../../../data/two_factor_repository.dart';
import '../../../l10n/app_localizations.dart';

/// Luồng bật xác thực 2 lớp (feature 043): quét QR → nhập mã đầu tiên → lưu mã
/// dự phòng. Dùng chung cho hộp thoại cài đặt và màn bắt buộc thiết lập.
class TwoFactorSetupFlow extends ConsumerStatefulWidget {
  const TwoFactorSetupFlow({super.key, required this.onFinished});

  /// Gọi khi người dùng đã bật xong và xác nhận đã lưu mã dự phòng.
  final VoidCallback onFinished;

  @override
  ConsumerState<TwoFactorSetupFlow> createState() => _TwoFactorSetupFlowState();
}

class _TwoFactorSetupFlowState extends ConsumerState<TwoFactorSetupFlow> {
  final _code = TextEditingController();
  TwoFactorSetup? _setup;
  List<String>? _recoveryCodes;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _begin();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _begin() async {
    try {
      final setup = await ref.read(twoFactorRepositoryProvider).beginSetup();
      if (mounted) setState(() => _setup = setup);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyErrorMessage(e));
    }
  }

  Future<void> _confirm() async {
    if (_code.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final codes = await ref
          .read(twoFactorRepositoryProvider)
          .enable(_code.text.trim());
      ref.invalidate(twoFactorStatusProvider);
      if (mounted) setState(() => _recoveryCodes = codes);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final recoveryCodes = _recoveryCodes;
    if (recoveryCodes != null) return _buildRecoveryCodes(l10n, recoveryCodes);
    final setup = _setup;
    if (setup == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : Text(_error!, style: const TextStyle(color: AppColors.unreadRed));
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.twoFactorScanQr, style: const TextStyle(fontSize: 14)),
        const SizedBox(height: 12),
        Center(
          child: Container(
            color: Colors.white,
            padding: const EdgeInsets.all(8),
            child: QrImageView(data: setup.otpauthUri, size: 180),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.twoFactorManualKey,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        SelectableText(
          setup.secret,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 13,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 16),
        Text(l10n.twoFactorEnterCode, style: const TextStyle(fontSize: 14)),
        const SizedBox(height: 8),
        TextField(
          controller: _code,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          maxLength: 6,
          decoration: InputDecoration(
            hintText: l10n.twoFactorCodeHint,
            border: const OutlineInputBorder(),
            counterText: '',
            errorText: _error,
          ),
          onSubmitted: (_) => _confirm(),
        ),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: _busy ? null : _confirm,
          child: Text(l10n.twoFactorConfirm),
        ),
      ],
    );
  }

  Widget _buildRecoveryCodes(AppLocalizations l10n, List<String> codes) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.twoFactorRecoveryTitle,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.twoFactorRecoveryBody,
          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.paneAltBg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: SelectableText(
            codes.join('\n'),
            style: const TextStyle(fontFamily: 'monospace', height: 1.6),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.copy, size: 16),
          label: Text(l10n.twoFactorCopyCodes),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: codes.join('\n')));
            if (mounted) AppToast.show(context, l10n.twoFactorCodesCopied);
          },
        ),
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: widget.onFinished,
          child: Text(l10n.twoFactorDone),
        ),
      ],
    );
  }
}
